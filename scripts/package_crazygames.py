#!/usr/bin/env python3
"""Package a verified web build for CrazyGames without a compiler dependency."""

import argparse
import json
import re
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZIP_STORED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
from web_artifacts import checked_web
BYTES_LIMIT = 50 * 1024 * 1024
FILE_LIMIT = 1500


def portal_page(page):
    # Keep the actual current loader and loading UI; portals launch directly
    # into the player and carry no website navigation or absolute asset URLs.
    styles = re.findall(r"<style[^>]*>.*?</style>", page, re.S)
    loader = re.search(r'<script type="module" id="shovey-player-loader">.*?</script>', page, re.S)
    start = page.find('<div id="loading"')
    if not styles or loader is None or start < 0 or start >= loader.start():
        raise ValueError("The web page has no current player loader")
    result = ('<!doctype html><html lang="en" class="game-mode"><head>'
              '<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">'
              '<title>Shovey</title>' + styles[-1] + '</head><body>' +
              page[start:loader.start()] + re.sub(r'const runtimeOrigin = [^;]*;', 'const runtimeOrigin = "";', loader.group()) + '</body></html>')
    if any(token in result for token in ("https://", "http://", "gameHome", "fileBase", "loadFromHome")):
        raise ValueError("The web page cannot become relative-only")
    return result


def package(source, output):
    receipt = checked_web(source)
    revision = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True,
    ).strip()
    if receipt.get("packaging_revision", receipt.get("revision")) != revision:
        raise ValueError("The web build receipt names another revision")
    files = receipt.get("deployment_files", receipt["files"])
    if sum(record["bytes"] for record in files.values()) > BYTES_LIMIT:
        raise ValueError("The CrazyGames package exceeds 50 MiB")
    if len(files) > FILE_LIMIT:
        raise ValueError("The CrazyGames package exceeds 1500 files")
    page = portal_page((source / "index.html").read_text())
    output.parent.mkdir(parents=True, exist_ok=True)
    # Replace the final archive only after every source file has been read.
    with tempfile.TemporaryDirectory(prefix="shovey-crazygames-") as directory:
        temporary = Path(directory) / "crazygames.zip"
        with ZipFile(temporary, "w", compression=ZIP_STORED) as archive:
            for name in sorted(files):
                if name == "index.html":
                    archive.writestr(name, page.encode())
                else:
                    archive.write(source / name, name)
        shutil.copyfile(temporary, output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / "build/web")
    parser.add_argument("--output", type=Path, default=ROOT / "build/crazygames.zip")
    args = parser.parse_args()
    try:
        package(args.source, args.output)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error


if __name__ == "__main__":
    main()
