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
import subprocess
import sys
import tarfile
import tempfile
import xml.etree.ElementTree as XML
from zipfile import ZIP_STORED, ZipFile

sys.dont_write_bytecode = True
from player_assets import fuse, public_assets, stage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build"
ENTRY = ROOT / "main.lua"


def compiler():
    configured = os.environ.get("ZIRAN")
    if configured:
        path = Path(configured).expanduser().resolve(strict=True)
        return path
    for parent in ROOT.parents:
        path = parent / "ziran"
        if path.is_file() and (parent / "src/compiler").is_dir():
            return path
    found = shutil.which("ziran")
    if not found:
        raise SystemExit("Set ZIRAN to the current compiler launcher, or install ziran on PATH")
    return Path(found).resolve(strict=True)


def run(command, **options):
    subprocess.run([str(part) for part in command], cwd=ROOT, check=True, **options)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def check_image(path):
    with path.open("rb") as stream:
        if stream.read(4) != b"ZX02":
            raise SystemExit(f"{path}: expected a current ZX image")


def build_image(source, output):
    OUT.mkdir(exist_ok=True)
    run([compiler(), "build", source, "-o", output])
    check_image(output)
    return output


def asset_archive():
    output = OUT / "shovey-assets.zip"
    with ZipFile(output, "w", compression=ZIP_STORED) as archive:
        archive.comment = b"Ziran love"
        for path in sorted({ROOT / item for item in public_assets()}):
            archive.write(path, path.relative_to(ROOT).as_posix())
    return output


def collection():
    image = build_image(ENTRY, OUT / "shovey.zx")
    assets = asset_archive()
    receipt = {
        "id": "arcade.shovey-player", "entry": "main.lua",
        "version": json.loads((ROOT / "version.json").read_text())["version"],
        "format": "ZX02", "sha256": digest(image),
        "bytes": image.stat().st_size, "assets_sha256": digest(assets),
        "save_identity": "arcade.shovey", "island_bundled": False,
    }
    (OUT / "shovey.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(f"Built {image} from main.lua")
    return image


def linux():
    output = OUT / "shovey"
    run([compiler(), "build", ENTRY, "--target", "native", "-o", output])
    fuse(output)
    version = json.loads((ROOT / "version.json").read_text())["version"]
    download = OUT / f"shovey-v{version}-linux-x86_64.tar.gz"
    with tarfile.open(download, "w:gz") as archive:
        archive.add(output, arcname="shovey/shovey")
        archive.add(ROOT / "LICENSE", arcname="shovey/LICENSE")
        archive.add(ROOT / "packaging/linux/xyz.waozi.shovey.desktop",
                    arcname="shovey/xyz.waozi.shovey.desktop")
        archive.add(ROOT / "assets/branding/shovey-icon.png", arcname="shovey/shovey-icon.png")
    print(f"Built {output} and {download}")
    return output


def island_package():
    source = ROOT / "src/island/guest.tsx"
    if not source.is_file():
        raise SystemExit("Island building requires the private Lua source")
    output = build_image(source, OUT / "shovey-island.zx")
    # This is a conversion candidate, not a replacement for any published hash.
    descriptor = json.loads((ROOT / "packaging/island.json").read_text())
    descriptor.update(format="ZX02", sha256=digest(output), bytes=output.stat().st_size)
    (OUT / "shovey-island.json").write_text(json.dumps(descriptor, indent=2) + "\n")
    print(f"Built private Island candidate {output}; published descriptor unchanged")


def android(args):
    if args.gplay or args.bundle:
        raise SystemExit("The current Play Billing provider must be integrated before building the Play edition")
    tool = compiler()
    android_script = tool.parent / "android/build.sh"
    if not android_script.is_file():
        raise SystemExit("The current Ziran Android build script is required")
    version = json.loads((ROOT / "version.json").read_text())
    output = Path(args.output).resolve() if args.output else OUT / (
        "shovey-unsigned.apk" if args.release else "shovey.apk")
    output.parent.mkdir(parents=True, exist_ok=True)
    cache = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache")))
    cache = cache / "ziran/projects" / hashlib.sha256(str(ROOT).encode()).hexdigest()
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="shovey-assets-", dir=cache) as temporary:
        assets = Path(temporary) / "assets"
        stage(assets)
        manifest = ROOT / "packaging/android/LoveManifest.xml"
        if not args.release:
            namespace = "http://schemas.android.com/apk/res/android"
            XML.register_namespace("android", namespace)
            tree = XML.parse(manifest)
            tree.getroot().find("application").set("{" + namespace + "}debuggable", "true")
            manifest = Path(temporary) / "AndroidManifest.xml"
            tree.write(manifest, encoding="utf-8", xml_declaration=True)
        env = dict(os.environ, ZIRAN_ANDROID_ASSETS=str(assets),
                   ZIRAN_ANDROID_PACKAGE=args.application_id or "xyz.waozi.shovey",
                   ZIRAN_ANDROID_MANIFEST=str(manifest),
                   ZIRAN_ANDROID_RES=str(ROOT / "packaging/android/res"),
                   ZIRAN_ANDROID_VERSION_CODE=str(version["version_code"]),
                   ZIRAN_ANDROID_VERSION_NAME=version["version"],
                   ZIRAN_ANDROID_ABIS=args.abis.replace(",", " "),
                   ZIRAN_ANDROID_APK=str(output),
                   ZIRAN_ANDROID_SIGNING="unsigned" if args.release else "debug")
        run(["sh", android_script, "build", ENTRY], env=env)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("collection", "zx", "linux", "island-package"):
        commands.add_parser(name)
    droid = commands.add_parser("android")
    editions = droid.add_mutually_exclusive_group()
    for name in ("release", "gplay", "bundle"):
        editions.add_argument("--" + name, action="store_true")
    droid.add_argument("--application-id")
    droid.add_argument("--output")
    droid.add_argument("--abis", default="arm64-v8a,armeabi-v7a")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    if args.command in ("collection", "zx"):
        collection()
    elif args.command == "linux":
        linux()
    elif args.command == "island-package":
        island_package()
    else:
        android(args)


if __name__ == "__main__":
    main()
