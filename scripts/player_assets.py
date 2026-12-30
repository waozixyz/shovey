"""Attach the public game assets to the Linux executable, or
stage them for an Android package."""

from functools import cache
import json
import shutil
import sys
import tempfile
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile


APP = Path(__file__).resolve().parent.parent


@cache
def approved_previews():
    # The editor can have private levels with the same numbers. Package only
    # the public manifest and keep its output separate from editor thumbnails.
    sys.path.insert(0, str(APP))
    from tools.levels.levels import load, previews
    output = Path("assets/shovey/previews")
    entries = load("approved")
    previews(10, APP / output, entries=entries)
    return tuple(output / folder / f"{entry['number']}.png"
                 for folder in ("levels", "levels-landscape") for entry in entries)


def public_assets():
    art = Path("assets/shovey")
    sprites = art / "sprites"
    yield Path("levels/approved.boards")
    yield from approved_previews()
    yield art / "pip.png"
    for name in ("common.otf", "ja.otf", "ko.otf", "zh.otf", "LICENSE.txt"):
        yield art / "fonts" / name
    yield sprites / "atlas.frames"
    yield sprites / "atlas.png"
    description = json.loads((APP / sprites / "atlas.json").read_text())
    for page in description.get("pages", []):
        yield sprites / page["image"]
    yield sprites / "player-down.png"
    for skin in range(1, 10):
        yield sprites / f"skin-{skin}-player-down.png"
    for suffix in ("-portrait.jpg", "-landscape.jpg", "-logo.png"):
        yield Path("assets/player") / ("shovey" + suffix)
    for directory, extension in (("boat", "png"), ("controls", "png"), ("shop", "png"), ("collectibles", "png"), ("sounds", "wav")):
        yield from (APP / art / directory).glob(f"*.{extension}")


def fuse(executable):
    paths = {APP / path for path in public_assets()}
    with tempfile.TemporaryDirectory(prefix="shovey-fuse-") as scratch:
        output = Path(scratch) / executable.name
        shutil.copyfile(executable, output)
        with ZipFile(output, "a", compression=ZIP_STORED, allowZip64=False) as data:
            if data.namelist():
                raise ValueError(f"{executable} is already fused")
            data.comment = b"Ziran love"
            for path in sorted(paths):
                with path.open("rb") as source, data.open(path.relative_to(APP).as_posix(), "w") as target:
                    shutil.copyfileobj(source, target)
        shutil.copymode(executable, output)
        shutil.copyfile(output, executable)


def stage(directory, *, private=False):
    paths = {APP / path for path in public_assets()}
    secret = APP / "levels/secret.json"
    if private and secret.is_file():
        paths.add(secret)
    for path in sorted(paths):
        target = directory / path.relative_to(APP)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--stage":
        stage(Path(sys.argv[2]))
    elif len(sys.argv) == 2:
        fuse(Path(sys.argv[1]).resolve(strict=True))
    else:
        raise SystemExit(f"Usage: {Path(sys.argv[0]).name} EXECUTABLE | --stage DIRECTORY")
