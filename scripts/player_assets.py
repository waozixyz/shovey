"""Attach the public Classic and editor assets to the Linux executable, or
stage them for an Android package."""

import json
import shutil
import sys
import tempfile
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile


APP = Path(__file__).resolve().parent.parent


def public_assets():
    art = Path("assets/shovey")
    sprites = art / "sprites"
    world_map = art / "world-map"
    scenes = world_map / "scenes.json"
    yield Path("levels/approved.json")
    yield art / "pip.png"
    for name in ("ja.otf", "ko.otf", "zh.otf", "LICENSE.txt"):
        yield art / "fonts" / name
    yield sprites / "atlas.json"
    yield sprites / "atlas.png"
    yield sprites / "player-down.png"
    for skin in range(1, 8):
        yield sprites / f"skin-{skin}-player-down.png"
    for cover in ("shovey", "shovey-editor"):
        for suffix in ("-portrait.jpg", "-landscape.jpg", "-logo.png"):
            yield Path("assets/player") / (cover + suffix)
    for directory, extension in (("controls", "png"), ("shop", "png"), ("collectibles", "png"), ("sounds", "wav")):
        yield from (APP / art / directory).glob(f"*.{extension}")
    yield scenes
    yield world_map / "shovey-avatar.png"
    for scene in json.loads((APP / scenes).read_text(encoding="utf-8"))["scenes"]:
        for orientation in ("portrait", "landscape"):
            path = Path(scene[orientation]["path"])
            if path.parent != world_map or path.suffix != ".webp":
                raise ValueError(f"Invalid world map asset path {path}")
            yield path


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
