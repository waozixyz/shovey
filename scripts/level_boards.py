#!/usr/bin/env python3
"""Write levels/approved.boards, what the game reads at startup.

levels/approved.json stays the source. Run this after changing it: the game
only splits lines, so every check of the level data happens here."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WIDTH, HEIGHT, MOST = 12, 20, 500
HEX = set("0123456789abcdef")


def rows_text(rows):
    if not isinstance(rows, list) or len(rows) != HEIGHT:
        raise ValueError("expected 20 board rows")
    for number, row in enumerate(rows, 1):
        if not isinstance(row, str) or len(row) != WIDTH * 2 or not HEX.issuperset(row):
            raise ValueError(f"expected 12 two-digit hex cells in row {number}")
    return "".join(rows)


def level_lines(level):
    variant = level.get("engine_variant") or {}
    tiles = variant.get("tiles") or level.get("tiles")
    decorations = variant.get("decorations") or level.get("decorations")
    board = rows_text(variant.get("cells") or level.get("cells"))
    if tiles:
        board += rows_text(tiles)
    if decorations:
        if not tiles:
            raise ValueError("decorations require the tile layer")
        board += rows_text(decorations)
    solution = variant.get("solution") or level.get("solution") or ""
    if "\n" in solution:
        raise ValueError("a solution is one line")
    return [board, solution]


def render(document):
    if document.get("edition") != "classic":
        raise ValueError("expected a Classic campaign")
    if document.get("width", WIDTH) != WIDTH or document.get("height", HEIGHT) != HEIGHT:
        raise ValueError("invalid campaign size")
    entries = document["levels"]
    if len(entries) > MOST:  # the editor's starter campaign is empty
        raise ValueError("invalid campaign size")
    lines = ["SHOVEYBOARDS 1", str(len(entries))]
    for number, entry in enumerate(entries, 1):
        if entry.get("number") != number:
            raise ValueError("campaign levels must be numbered sequentially")
        lines += level_lines(entry)
    for entry in document.get("hidden_levels") or []:
        if entry.get("name") == "29a":
            lines += ["29a"] + level_lines(entry)
    return "".join(line + "\n" for line in lines)


def write(root=ROOT):
    text = render(json.loads((root / "levels/approved.json").read_text()))
    target = root / "levels/approved.boards"
    target.with_suffix(".boards.tmp").write_text(text)
    target.with_suffix(".boards.tmp").replace(target)


if __name__ == "__main__":
    write()
