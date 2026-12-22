#!/usr/bin/env python3
"""Write atlas.frames, where the game looks up its sprites.

atlas.json stays the source. Run this after changing it. The lines are sorted
and equally long, so the game reads only the few it needs to find a sprite."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FOLDER = "assets/shovey/sprites"
NAME = 30


def render(description):
    pages = [description, *description.get("pages", [])]
    lines, seen = [f"SPRITES 1 {len(pages)}"], set()
    lines += ["{} {} {}".format(page["image"], *page["size"]) for page in pages]
    frames = []
    for number, page in enumerate(pages, 1):
        for name, box in page["frames"].items():
            if name in seen or len(name) > NAME or not name.isascii() or " " in name:
                raise ValueError(f"{name}: expected one page and at most {NAME} plain letters")
            if len(box) != 4 or not all(0 <= edge <= 9999 for edge in box):
                raise ValueError(f"{name}: invalid frame")
            seen.add(name)
            frames.append(f"{name:<{NAME}} {number}" + "".join(f" {edge:04d}" for edge in box))
    return "".join(line + "\n" for line in lines + sorted(frames))


def write(root=ROOT):
    folder = Path(root) / FOLDER
    text = render(json.loads((folder / "atlas.json").read_text()))
    (folder / "atlas.frames.tmp").write_text(text)
    (folder / "atlas.frames.tmp").replace(folder / "atlas.frames")


if __name__ == "__main__":
    write()
