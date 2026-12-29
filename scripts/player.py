#!/usr/bin/env python3
"""Build Shovey's Lua player with the current Ziran compiler.

All public targets use main.lua. Island is a separate private guest image;
published Island descriptors and payload hashes are never rewritten by a build.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import xml.etree.ElementTree as XML
from zipfile import ZIP_STORED, ZipFile, ZipInfo

sys.dont_write_bytecode = True
from player_assets import fuse, public_assets, stage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build"
ENTRY = ROOT / "main.lua"


def compiler():
    configured = os.environ.get("ZIRAN")
    if configured:
        path = Path(configured).expanduser().resolve(strict=True)
        if path != ROOT / "scripts/ziran.sh":
            return path
    for parent in ROOT.parents:
        path = parent / "ziran/ziran/ziran"
        if path.is_file() and (path.parent / "src/compiler").is_dir():
            return path
    # A standalone source build uses its exact compiler pin. An unrelated
    # installed CLI is not evidence that it can build this image format.
    from toolchain import prepare
    cache = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache")))
    return prepare(cache)


def run(command, **options):
    subprocess.run([str(part) for part in command], cwd=ROOT, check=True, **options)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def check_image(path):
    # Revision 2 adds public type descriptors to the same ZX01 program. The
    # last word names the required features: compact code, blocks and text,
    # optionally followed by parents (16) and source lines (32).
    with path.open("rb") as stream:
        header = stream.read(16)
    current = len(header) == 16
    if current:
        magic, revision, size, features = struct.unpack("<4sIII", header)
        current = (magic == b"ZX01" and revision in (1, 2)
                   and size == path.stat().st_size and (features & ~(16 | 32)) == 7)
    if not current:
        raise SystemExit(f"{path}: expected a current ZX image")


def build_image(source, output):
    output.parent.mkdir(parents=True, exist_ok=True)
    run([compiler(), "build", source, "--target", "zx01", "-o", output])
    check_image(output)
    return output


def asset_archive(directory=None):
    directory = Path(directory) if directory is not None else OUT
    output = directory / "shovey-assets.zip"
    with ZipFile(output, "w", compression=ZIP_STORED) as archive:
        archive.comment = b"Ziran love"
        for path in sorted({ROOT / item for item in public_assets()}):
            # Use fixed ZIP metadata independent of checkout times and umask.
            info = ZipInfo(path.relative_to(ROOT).as_posix())
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            with path.open("rb") as source, archive.open(info, "w") as target:
                shutil.copyfileobj(source, target)
    return output


def release():
    return json.loads((ROOT / "version.json").read_text())


def checked_collection(folder=None, *, version=None):
    folder = Path(folder) if folder is not None else OUT
    receipt = json.loads((folder / "shovey.json").read_text())
    if receipt.get("id") != "arcade.shovey-player" or receipt.get("version") != (version or release()["version"]):
        raise ValueError("Portable payloads are not this release")
    if receipt.get("format") != "ZX01" or receipt.get("save_identity") != "arcade.shovey" or receipt.get("island_bundled") is not False:
        raise ValueError("Portable payload contract differs")
    image, assets = folder / "shovey.zx", folder / "shovey-assets.zip"
    check_image(image)
    if image.stat().st_size != receipt["bytes"] or digest(image) != receipt["sha256"]:
        raise ValueError("Portable game image changed")
    if digest(assets) != receipt["assets_sha256"]:
        raise ValueError("Portable game assets changed")
    # Extraction consumers use the same explicit public asset set.
    with ZipFile(assets) as archive:
        expected = {Path(item).relative_to(ROOT).as_posix() if Path(item).is_absolute() else Path(item).as_posix() for item in public_assets()}
        names = archive.namelist()
        if len(names) != len(set(names)) or set(names) != expected:
            raise ValueError("Portable assets differ from the public asset set")
    return receipt


def stage_collection_data(destination, receipt=None):
    current = checked_collection()
    if receipt is not None and receipt != current:
        raise ValueError("Portable receipt changed before staging")
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    for name in ("shovey.zx", "shovey.json", "shovey-assets.zip"):
        shutil.copyfile(OUT / name, destination / name)
    checked_collection(destination)


def collection(directory=None):
    directory = Path(directory) if directory is not None else OUT
    image = build_image(ENTRY, directory / "shovey.zx")
    assets = asset_archive(directory)
    receipt = {
        "id": "arcade.shovey-player", "entry": "main.lua",
        "version": json.loads((ROOT / "version.json").read_text())["version"],
        "format": "ZX01", "sha256": digest(image),
        "bytes": image.stat().st_size, "assets_sha256": digest(assets),
        "save_identity": "arcade.shovey", "island_bundled": False,
        "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
    }
    (directory / "shovey.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(f"Built {image} from main.lua")
    return image


def linux(directory=None):
    directory = Path(directory) if directory is not None else OUT
    image = collection(directory)
    output = directory / "shovey"
    runtime = directory / "shovey-runtime"
    # Package the ZX runner and the exact providers selected by the game. Keep
    # the linked image beside the launcher and bind compiled code to it.
    with tempfile.TemporaryDirectory(prefix="shovey-linux-", dir=directory) as scratch:
        ready = Path(scratch) / runtime.name
        run([compiler(), "package", image, "--sdk-from", ENTRY, "-o", ready])
        config = ready / "launch.json"
        launch = json.loads(config.read_text())
        if launch["image"] != image.name or digest(ready / image.name) != digest(image):
            raise ValueError("Packaged game differs from the portable ZX image")
        if launch.get("aot") != "program.so" or not (ready / "program.so").is_file():
            raise ValueError("Missing ZX01 native application code")
        receipt = directory / "shovey.json"
        metadata = json.loads(receipt.read_text())
        metadata["aot_sha256"] = digest(ready / "program.so")
        receipt.write_text(json.dumps(metadata, indent=2) + "\n")
        (ready / image.name).unlink()
        launch["image"] = "../" + image.name
        config.write_text(json.dumps(launch, indent=2) + "\n")
        stage(ready)
        from PIL import Image
        with Image.open(ROOT / "assets/branding/shovey-icon.png") as icon:
            icon.resize((512, 512), Image.Resampling.LANCZOS).save(ready / "ziran-icon.png")
        if runtime.exists():
            runtime.rename(Path(scratch) / "previous")
        ready.rename(runtime)
        launcher = Path(scratch) / "shovey"
        shutil.copyfile(ROOT / "packaging/linux/shovey", launcher)
        launcher.chmod(0o755)
        launcher.replace(output)
    version = json.loads((ROOT / "version.json").read_text())["version"]
    downloads = directory / "downloads"
    downloads.mkdir(exist_ok=True)
    download = downloads / f"shovey-v{version}-linux-x86_64.tar.gz"
    with tarfile.open(download, "w:gz") as archive:
        archive.add(output, arcname="shovey/shovey")
        archive.add(runtime, arcname="shovey/" + runtime.name)
        for name in ("shovey.zx", "shovey.json", "shovey-assets.zip"):
            archive.add(directory / name, arcname="shovey/" + name)
        archive.add(ROOT / "LICENSE", arcname="shovey/LICENSE")
        archive.add(ROOT / "packaging/linux/xyz.waozi.shovey.desktop",
                    arcname="shovey/xyz.waozi.shovey.desktop")
        archive.add(ROOT / "assets/branding/shovey-icon.png", arcname="shovey/shovey-icon.png")
    print(f"Built {output} and {download}")
    return output


def windows():
    from windows import prepare, prepare_compiler, runtime_files
    root, resolver = prepare()
    cc, objdump = prepare_compiler()
    env = dict(os.environ, ZIRAN_WINDOWS_PKG_CONFIG=str(resolver))
    env.setdefault("ZIRAN_WINDOWS_CC", str(cc))
    image = collection()
    output = OUT / "shovey.exe"
    run([compiler(), "build", image, "--sdk-from", ENTRY, "--target", "windows", "-o", output], env=env)
    fuse(output)
    dependencies = runtime_files(output, root, str(objdump))
    downloads = OUT / "downloads"
    downloads.mkdir(exist_ok=True)
    download = downloads / f"shovey-v{release()['version']}-windows-x86_64.zip"
    with ZipFile(download, "w", compression=ZIP_STORED) as archive:
        archive.write(output, "Shovey/shovey.exe")
        for name in ("shovey.zx", "shovey.json", "shovey-assets.zip"):
            archive.write(OUT / name, "Shovey/" + name)
        archive.write(ROOT / "LICENSE", "Shovey/LICENSE")
        for path, name in dependencies:
            archive.write(path, "Shovey/" + name.as_posix())
    print(f"Built {output} and {download}")
    return output


def browser_build(source, destination, assets, version, revision):
    destination = Path(destination).resolve()
    # The browser output is dedicated to this target. Refuse to erase an
    # unrelated folder; successful builds replace only their own artifact set.
    if destination.is_symlink():
        raise ValueError("Browser output must be a real directory")
    previous = destination / "build.json"
    if destination.exists() and any(destination.iterdir()):
        if not previous.is_file():
            raise ValueError("Browser output contains files from another build")
        from web_artifacts import checked_web
        old = checked_web(destination)
        for name in old.get("deployment_files", old["files"]):
            (destination / name).unlink()
        previous.unlink()
    destination.mkdir(parents=True, exist_ok=True)
    # The game never waits inside a frame. Without support for that, phones draw much faster.
    env = dict(os.environ, ZIRAN_WEB_ASSETS=str(assets), ZIRAN_WEB_WAITS="0")
    run([compiler(), "build", source, "--sdk-from", ENTRY, "--target", "web", "-o", destination / "index"], env=env)
    page = destination / "index.html"
    page.write_text(page.read_text().replace("<title>Ziran</title>", "<title>Shovey</title>"))
    receipt = dict(id="arcade.shovey-player", version=version, revision=revision,
                   source_revision=revision, entry="main.lua", island_bundled=False)
    browser_receipt(destination, receipt)
    return destination


def browser_receipt(destination, receipt):
    from web_artifacts import checked_web, file_record
    receipt["files"] = {path.relative_to(destination).as_posix(): file_record(path)
                        for path in sorted(destination.rglob("*")) if path.is_file() and path.name != "build.json"}
    (destination / "build.json").write_text(json.dumps(receipt, indent=2) + "\n")
    checked_web(destination)


def finish_browser(destination, *, assets=ROOT, icon=None, game_sha256=None, runtime_origin=""):
    """Give every runtime dependency an immutable name before adding the site."""
    destination = Path(destination)
    metadata = json.loads((destination / "build.json").read_text())
    if game_sha256 is not None and digest(destination / "index-web.zx") != game_sha256:
        raise ValueError("Browser compiler changed the released ZX image")
    source_files = metadata["files"]
    fingerprint = hashlib.sha256(json.dumps(source_files, sort_keys=True).encode()).hexdigest()
    prefix = "runtime-" + fingerprint[:24] + "-"
    names = {name: prefix + name for name in source_files if name != "index.html"}
    # The compiler emits a flat artifact set. Rewrite its exact output names,
    # including fetch and Emscripten package names, before moving the files.
    if any("/" in name for name in names):
        raise ValueError("Unexpected nested compiler browser output")
    for old, new in names.items():
        path = destination / old
        if path.suffix in (".js", ".mjs"):
            text = path.read_text()
            for before in sorted(names, key=len, reverse=True):
                # Original generated names share prefixes; placeholders prevent
                # a renamed dependency being replaced for a second time.
                text = text.replace(before, "@@SHOVEY:" + str(list(names).index(before)) + "@@")
            for i, before in enumerate(names):
                text = text.replace("@@SHOVEY:" + str(i) + "@@", names[before])
            path.write_text(text)
        path.rename(destination / new)
    entry = names["index.js"]
    # Cloudflare Pages can serve a previous deployment's fixed-name files
    # while it propagates a new deployment. The fixed-name entry page and
    # bootstrap therefore never name the hashed runtime: they read the
    # fresh receipt and import its runtime_entry, so a stale page still
    # starts the deployed build. Hashed runtime files stay immutable.
    (destination / "index.js").write_text(
        "const response = await fetch(new URL('build.json', import.meta.url), {cache: 'no-store'});\n"
        "if (!response.ok) throw Error('Missing Shovey receipt');\n"
        "const receipt = await response.json();\n"
        "await import(new URL('./' + receipt.runtime_entry, import.meta.url));\n")
    page_pictures(destination, assets=assets, icon=icon)
    page = (ROOT / "site/index.html").read_text().replace("__SHOVEY_RUNTIME_ORIGIN__", json.dumps(runtime_origin)).replace("__SHOVEY_ASSET_BASE__", runtime_origin or "./")
    (destination / "index.html").write_text(page)
    (destination / "_headers").write_text(
        "/*\n"
        "  Access-Control-Allow-Origin: *\n"
        "/\n"
        "  Cache-Control: no-cache\n"
        "/index.html\n"
        "  Cache-Control: no-cache\n"
        "/index.js\n"
        "  Cache-Control: no-cache\n"
        "/build.json\n"
        "  Cache-Control: no-cache\n")
    metadata["runtime_entry"] = entry
    metadata["image"] = names["index-web.zx"]
    metadata["runtime_sha256"] = fingerprint
    if game_sha256 is not None:
        metadata["game_sha256"] = game_sha256
    browser_receipt(destination, metadata)
    return destination


def install_browser(source, destination):
    from web_artifacts import checked_web
    source, destination = Path(source), Path(destination)
    checked_web(source)
    if destination.is_symlink():
        raise ValueError("Browser output must be a real directory")
    if destination.exists() and any(destination.iterdir()):
        checked_web(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    # Stage the complete verified output on the target filesystem first. A
    # compile or packaging error never makes half a build the stable artifact.
    with tempfile.TemporaryDirectory(prefix="shovey-web-install-", dir=destination.parent) as temporary:
        ready = Path(temporary) / "ready"
        shutil.copytree(source, ready)
        checked_web(ready)
        if destination.exists():
            shutil.rmtree(destination)
        ready.rename(destination)
    return destination


def web(output=None):
    destination = Path(output).resolve() if output else OUT / "web"
    assets = OUT / "web-assets"
    if assets.exists():
        shutil.rmtree(assets)
    stage(assets)
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    with tempfile.TemporaryDirectory(prefix="shovey-web-build-") as temporary:
        result = browser_build(ENTRY, Path(temporary) / "web", assets, release()["version"], revision)
        finish_browser(result, assets=assets, icon=ROOT / "assets/branding/shovey-icon.png")
        install_browser(result, destination)
    result = destination
    print(f"Built current Shovey browser application at {result}")
    return result


def site(download, output):
    download = Path(download)
    metadata = json.loads((download / "shovey.json").read_text())
    receipt = checked_collection(download, version=metadata["version"])
    # The public release's exact ZIP is staged; no source art or private local
    # files can change the released game while compiling its browser providers.
    with tempfile.TemporaryDirectory(prefix="shovey-site-") as scratch:
        assets = Path(scratch) / "assets"
        with ZipFile(download / "shovey-assets.zip") as archive:
            archive.extractall(assets)
        destination = browser_build(download / "shovey.zx", Path(scratch) / "web", assets,
                                    receipt["version"], receipt["revision"])
        finish_browser(destination, assets=assets, icon=download / "shovey-icon.png",
                       game_sha256=receipt["sha256"], runtime_origin="https://shovey.xyz/")
        install_browser(destination, output)
    return Path(output)


def page_pictures(destination, *, assets=ROOT, icon=None):
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    for source, target in (("assets/player/shovey-landscape.jpg", "title-landscape.jpg"),
                           ("assets/player/shovey-portrait.jpg", "title-portrait.jpg"),
                           ("assets/player/shovey-logo.png", "logo.png"),
                           ("assets/branding/shovey-icon.png", "icon-192.png"),
                           ("docs/screenshots/hero.png", "classic-board.png"),
                           ("src/web/privacy.html", "privacy.html")):
        origin = ROOT / source if source.startswith(("src/", "docs/")) else assets / source
        if target == "icon-192.png" and icon is not None:
            origin = icon
        shutil.copyfile(origin, destination / target)
    (destination / "manifest.webmanifest").write_text(json.dumps(dict(name="Shovey", short_name="Shovey",
        start_url="./?play", display="standalone", background_color="#10231d", theme_color="#10231d",
        icons=[dict(src="icon-192.png", sizes="256x256", type="image/png")])) + "\n")


def island_package():
    source = ROOT / "src/island/guest.tsx"
    if not source.is_file():
        raise SystemExit("Island building requires the private Lua source")
    output = build_image(source, OUT / "shovey-island.zx")
    # This is a conversion candidate, not a replacement for any published hash.
    descriptor = json.loads((ROOT / "packaging/island.json").read_text())
    descriptor.update(format="ZX01", sha256=digest(output), bytes=output.stat().st_size)
    (OUT / "shovey-island.json").write_text(json.dumps(descriptor, indent=2) + "\n")
    print(f"Built private Island candidate {output}; published descriptor unchanged")


def normalize_fdroid_apk(apk, env):
    # The SDK appends dex and native libraries with the builder's timestamps,
    # user IDs and directory order. Normalize the unsigned archive before the
    # F-Droid comparison and signing, retaining each entry's compression mode.
    sdk = Path(env.get("ANDROID_SDK_ROOT") or env.get("ANDROID_HOME") or Path.home() / "Android/Sdk")
    with tempfile.TemporaryDirectory(prefix="shovey-fdroid-", dir=apk.parent) as scratch:
        packed = Path(scratch) / "packed.apk"
        aligned = Path(scratch) / "aligned.apk"
        with ZipFile(apk) as source, ZipFile(packed, "w") as destination:
            for item in sorted(source.infolist(), key=lambda entry: entry.filename):
                if item.is_dir():
                    continue
                info = ZipInfo(item.filename)
                info.compress_type = item.compress_type
                with source.open(item) as reader, destination.open(info, "w") as writer:
                    shutil.copyfileobj(reader, writer)
        run([sdk / "build-tools/36.0.0/zipalign", "-P", "16", "4", packed, aligned], env=env)
        aligned.replace(apk)


def android(args):
    tool = compiler()
    android_script = tool.parent / "android/build.sh"
    if not android_script.is_file():
        raise SystemExit("The current Ziran Android build script is required")
    version = json.loads((ROOT / "version.json").read_text())
    edition = "gplay" if args.gplay or args.bundle else "fdroid" if args.fdroid else "direct"
    development = edition == "direct" and not args.release
    # The release's content under its own name, unable to reach a server.
    offline = args.offline
    source = ROOT / ("main-" + edition + ".lua") if edition != "direct" else ENTRY
    if args.output:
        output = Path(args.output).resolve()
    elif args.bundle:
        output = OUT / "fdroid/shovey-gplay.aab"
    elif args.gplay:
        output = OUT / "fdroid/shovey-gplay.apk"
    elif args.fdroid:
        output = OUT / "fdroid/shovey.apk"
    elif args.release:
        output = OUT / "shovey-direct.apk"
    elif offline:
        output = OUT / "shovey-offline.apk"
    else:
        output = OUT / "shovey.apk"
    output.parent.mkdir(parents=True, exist_ok=True)
    cache = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache")))
    cache = cache / "ziran/projects" / hashlib.sha256(str(ROOT).encode()).hexdigest()
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="shovey-assets-", dir=cache) as temporary:
        assets = Path(temporary) / "assets"
        stage(assets, private=development and not offline)
        (assets / "shovey.json").write_text(json.dumps({
            "id": "arcade.shovey-player", "entry": source.name,
            "version": version["version"], "edition": edition,
            "save_identity": "arcade.shovey", "island_bundled": False,
        }, indent=2) + "\n")
        manifest = ROOT / "packaging/android/LoveManifest.xml"
        if development:
            namespace = "http://schemas.android.com/apk/res/android"
            XML.register_namespace("android", namespace)
            tree = XML.parse(manifest)
            tree.getroot().find("application").set("{" + namespace + "}debuggable", "true")
            if offline:
                # The marker also stops Ziran from adding what a module asks for.
                tools = "http://schemas.android.com/tools"
                XML.register_namespace("tools", tools)
                for permission in tree.getroot().findall("uses-permission"):
                    if permission.get("{" + namespace + "}name") == "android.permission.INTERNET":
                        permission.set("{" + tools + "}node", "remove")
            manifest = Path(temporary) / "AndroidManifest.xml"
            tree.write(manifest, encoding="utf-8", xml_declaration=True)
        env = dict(os.environ, ZIRAN_ANDROID_ASSETS=str(assets),
                   ZIRAN_ANDROID_PACKAGE=args.application_id or
                   ("xyz.waozi.shovey.offline" if offline else "xyz.waozi.shovey"),
                   ZIRAN_ANDROID_MANIFEST=str(manifest),
                   ZIRAN_ANDROID_RES=str(ROOT / "packaging/android/res"),
                   ZIRAN_ANDROID_VERSION_CODE=str(version["version_code"]),
                   ZIRAN_ANDROID_VERSION_NAME=version["version"],
                   ZIRAN_ANDROID_ABIS=args.abis.replace(",", " "),
                   ZIRAN_ANDROID_EDITION="standard" if edition == "direct" else edition,
                   ZIRAN_ANDROID_RECEIPT="shovey.json",
                   ZIRAN_ANDROID_TARGET_SDK="36",
                   ZIRAN_ANDROID_SIGNING="debug" if development else "unsigned")
        env["ZIRAN_ANDROID_BUNDLE" if args.bundle else "ZIRAN_ANDROID_APK"] = str(output)
        # Android links the cross-compiled audio libraries from the SDK's
        # dependency root. A newly downloaded SDK has no libraries there yet.
        deps = tool.parent / (env.get("ZIRAN_ANDROID_DEPS") or "build/android-deps")
        missing = [abi for abi in env["ZIRAN_ANDROID_ABIS"].split()
                   if not all((deps / abi / "lib/pkgconfig" / (name + ".pc")).is_file()
                              for name in ("opusfile", "vorbisfile", "samplerate"))]
        if missing:
            run(["sh", tool.parent / "modules/audio/prepare-android.sh"],
                env=dict(env, ZIRAN_ANDROID_ABIS=" ".join(missing)))
        run(["sh", android_script, "build", source], env=env)
        if edition == "fdroid":
            normalize_fdroid_apk(output, env)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("collection", "zx", "windows", "island-package"):
        commands.add_parser(name)
    desktop = commands.add_parser("linux")
    desktop.add_argument("--zx01-aot", type=Path, metavar="DIRECTORY",
                         help="build the native Linux player in a separate directory")
    browser = commands.add_parser("web")
    browser.add_argument("--output", type=Path)
    droid = commands.add_parser("android")
    editions = droid.add_mutually_exclusive_group()
    for name in ("release", "fdroid", "gplay", "bundle"):
        editions.add_argument("--" + name, action="store_true")
    editions.add_argument("--offline", action="store_true",
                          help="build a test app beside the real one, without internet access")
    droid.add_argument("--application-id")
    droid.add_argument("--output")
    droid.add_argument("--abis", default="arm64-v8a,armeabi-v7a")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    if args.command in ("collection", "zx"):
        collection()
    elif args.command == "linux":
        if args.zx01_aot is None:
            linux()
        else:
            destination = args.zx01_aot.resolve()
            if destination == OUT.resolve():
                parser.error("--zx01-aot needs a separate output directory")
            linux(destination)
    elif args.command == "windows":
        windows()
    elif args.command == "island-package":
        island_package()
    elif args.command == "web":
        web(args.output)
    else:
        android(args)


if __name__ == "__main__":
    main()
