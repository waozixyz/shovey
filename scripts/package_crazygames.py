#!/usr/bin/env python3
"""Package a verified web build for CrazyGames without a compiler dependency."""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZIP_STORED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
FILES = (
    "index.html", "index.js", "index.wasm", "index.data",
    "title-landscape.jpg", "title-portrait.jpg", "logo.png", "icon-192.png",
    "manifest.webmanifest", "icon.png",
)
BYTES_LIMIT = 50 * 1024 * 1024
FILE_LIMIT = 1500


def portal_page(page):
    for start_marker, end_marker in (
        ("  <!-- Website metadata -->", "  <!-- End website metadata -->"),
        ("    <!-- Website-only runtime fallback -->",
         "    <!-- End website-only runtime fallback -->"),
    ):
        while start_marker in page:
            start = page.index(start_marker)
            end = page.find(end_marker, start)
            if end < 0:
                raise ValueError("The web page cannot become relative-only")
            page = page[:start] + page[end + len(end_marker):]
    page = page.replace(
        "function gameFile(name) { return fileBase + name + '?v=' + buildRevision; }",
        "function gameFile(name) { return name + '?v=' + buildRevision; }",
    ).replace(
        "      runtimeScript.onerror = function() {\n"
        "        if (loadFromHome()) loadRuntime();\n"
        "        else Module.setStatus('Could not download Shovey.');\n"
        "      };",
        "      runtimeScript.onerror = function() { Module.setStatus('Could not download Shovey.'); };",
    )
    if any(token in page for token in ("https://", "gameHome", "fileBase", "loadFromHome")):
        raise ValueError("The web page cannot become relative-only")
    return page


def package(source, output):
    if not all((source / name).is_file() for name in FILES):
        missing = next(name for name in FILES if not (source / name).is_file())
        raise ValueError(f"The verified web build has no {missing}")
    if sum((source / name).stat().st_size for name in FILES) > BYTES_LIMIT:
        raise ValueError("The CrazyGames package exceeds 50 MiB")
    if len(FILES) > FILE_LIMIT:
        raise ValueError("The CrazyGames package exceeds 1500 files")
    receipt = source / "build.json"
    if not receipt.is_file():
        raise ValueError("The web build has no receipt")
    revision = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True,
    ).strip()
    if json.loads(receipt.read_text()).get("revision") != revision:
        raise ValueError("The web build receipt names another revision")
    page = portal_page((source / "index.html").read_text())
    output.parent.mkdir(parents=True, exist_ok=True)
    # Replace the final archive only after every source file has been read.
    with tempfile.TemporaryDirectory(prefix="shovey-crazygames-") as directory:
        temporary = Path(directory) / "crazygames.zip"
        with ZipFile(temporary, "w", compression=ZIP_STORED) as archive:
            for name in FILES:
                data = page.encode() if name == "index.html" else (source / name).read_bytes()
                archive.writestr(name, data)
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
