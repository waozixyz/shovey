#!/usr/bin/env python3
"""Build the pinned Ziran compiler and install Shovey's source providers."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "packaging/toolchain.json"


def source(directory, package, revision):
    if not re.fullmatch(r"(?:ziran|waozi)/[a-z0-9-]+", package) or not re.fullmatch(r"[a-f0-9]{40}", revision):
        raise ValueError(f"Invalid source pin for {package}")
    # The SDK's own checkout leaves an empty folder for each part it links.
    if directory.is_dir():
        directory.rmdir()
    checkout(directory, package, revision)
    if subprocess.check_output(["git", "-C", directory, "rev-parse", "HEAD"], text=True).strip() != revision:
        raise ValueError(f"Unexpected source revision for {package}")
    # Only the files belong to the build, not a repository around them.
    shutil.rmtree(directory / ".git")


# The website and the tests are most of the SDK and take no part in a build.
UNUSED = ["/site/", "/site-kryon/", "/tests/"]


def checkout(directory, package, revision):
    """Fetch one commit; ziran install reads each [sources] package from Git."""
    def git(*arguments):
        subprocess.run(["git", "-C", directory, *arguments], check=True, stdout=sys.stderr)

    new = not directory.exists()
    if new:
        directory.mkdir(parents=True)
        git("init", "--quiet")
        git("remote", "add", "origin", f"https://git.waozi.xyz/{package}.git")
        if package == "ziran/ziran":
            git("sparse-checkout", "set", "--no-cone", "/*", *("!" + path for path in UNUSED))
    elif not subprocess.run(["git", "-C", directory, "cat-file", "-e", revision + "^{commit}"],
                            stderr=subprocess.DEVNULL).returncode:
        return
    depth = ["--depth", "1"] if new else []
    if new and package == "ziran/ziran":
        depth.append("--filter=blob:none")
    for attempt in range(3):
        try:
            git("fetch", "--quiet", *depth, "origin" if new else f"https://git.waozi.xyz/{package}.git", revision)
            break
        except subprocess.CalledProcessError:
            if attempt == 2:
                raise
    if new:
        git("-c", "advice.detachedHead=false", "checkout", "--quiet", revision)


# The SDK repositories that are not modules, and where the SDK keeps them.
PARTS = {"ziran/ziran-compiler": "src/compiler", "ziran/zx-runtime": "zx-runtime",
         "ziran/zx-runner": "zx-runner", "ziran/zx-spec": "spec/zx-spec"}
# The compiler links the reader of each language as a repository of its own.
FRONTENDS = "src/compiler/frontends/"
FRONTEND = "ziran/ziran-compiler-"


def provider_path(root, name):
    owner, slug = name.split("/")
    if name in PARTS:
        return root / PARTS[name]
    if name.startswith(FRONTEND):
        return root / FRONTENDS / name.removeprefix(FRONTEND)
    return root / "modules" / slug if owner == "ziran" else root / "apps" / name


def pin(sdk):
    """Record the commits of an SDK checkout and of this project's lock."""
    def git(*arguments):
        return subprocess.check_output(["git", "-C", sdk, *arguments], text=True)

    links = {line.split()[3]: line.split()[2] for line in git("ls-tree", "-r", "HEAD").splitlines()
             if line.startswith("160000")}
    support = {name: links.pop(path) for name, path in PARTS.items()}
    support |= {"ziran/" + path.removeprefix("modules/"): revision for path, revision in links.items()
                if path.startswith("modules/")}
    parts = subprocess.check_output(["git", "-C", Path(sdk) / PARTS["ziran/ziran-compiler"], "ls-tree", "-r",
                                     support["ziran/ziran-compiler"]], text=True)
    support |= {FRONTEND + path.removeprefix("frontends/"): revision
                for _, kind, revision, path in map(str.split, parts.splitlines()) if kind == "commit"}
    locked = json.loads((ROOT / "ziran.lock").read_text())["packages"]
    providers = {name: package["commit"] for name, package in sorted(locked.items())}
    for name in providers.keys() & support.keys():
        if providers[name] != support.pop(name):
            raise SystemExit(f"{name}: ziran.lock and the SDK name different commits")
    pins = {"compiler": git("rev-parse", "HEAD").strip(), "support": dict(sorted(support.items())),
            "providers": providers}
    MANIFEST.write_text(json.dumps(pins, indent=2) + "\n")


def prepare_compiler_cache():
    # F-Droid reuses the recipe from its previous release. Make would otherwise
    # create ziran/ with GitLab's group-writable defaults before the compiler
    # checks it. Leave any existing directory and its permissions untouched.
    home = os.environ.get("XDG_CACHE_HOME")
    if home and Path(home).is_absolute():
        (Path(home) / "ziran").mkdir(mode=0o700, parents=True, exist_ok=True)


def prepare(cache):
    manifest = MANIFEST.read_bytes()
    pins = json.loads(manifest)
    cache = Path(cache).expanduser().resolve() / "shovey-toolchain"
    if cache.is_relative_to(ROOT):
        raise ValueError("Toolchain build cache must be outside the project")
    prepare_compiler_cache()
    target = cache / hashlib.sha256(manifest).hexdigest()
    if not target.exists():
        cache.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=cache) as temporary:
            root = Path(temporary) / "compiler"
            source(root, "ziran/ziran", pins["compiler"])
            with ThreadPoolExecutor(8) as downloads:
                sources = {**pins["support"], **pins["providers"]}
                # The compiler comes before the frontends inside it.
                for inside in (False, True):
                    list(downloads.map(lambda item: source(provider_path(root, item[0]), *item),
                                       [item for item in sources.items() if item[0].startswith(FRONTEND) == inside]))
            subprocess.run(["npm", "ci", "--no-audit", "--no-fund"], cwd=root, check=True, stdout=sys.stderr)
            subprocess.run(["make", "-j2", "build/ziran-compile"], cwd=root, check=True, stdout=sys.stderr)
            root.rename(target)
    return target / "ziran"


def install(tool):
    pins = json.loads(MANIFEST.read_text())
    locked = set(json.loads((ROOT / "ziran.lock").read_text())["packages"])
    providers = set(pins["providers"])
    if providers != locked:
        raise SystemExit(
            "packaging/toolchain.json must pin every locked package from source:"
            + "".join(f"\n  missing source pin: {name}" for name in sorted(locked - providers))
            + "".join(f"\n  source pin without locked package: {name}" for name in sorted(providers - locked))
        )
    # [sources] names the repositories next to this checkout. Install takes the
    # locked commits from them and never changes their files.
    paths = tomllib.loads((ROOT / "ziran.toml").read_text())["sources"]
    with ThreadPoolExecutor(8) as downloads:
        list(downloads.map(lambda item: checkout(ROOT / item[1], item[0], pins["providers"][item[0]]), paths.items()))
    subprocess.run([tool, "install"], cwd=ROOT, check=True, stdout=sys.stderr)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache"))))
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--pin", metavar="SDK", type=Path,
                        help="record the commits of this SDK checkout and of ziran.lock")
    options = parser.parse_args()
    if options.pin:
        pin(options.pin)
        raise SystemExit
    tool = prepare(options.cache)
    if options.install:
        install(tool)
    print(tool)
