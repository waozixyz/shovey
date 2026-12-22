#!/usr/bin/env python3
"""The game finds a sprite on the first atlas page that names it, so no name
may be on two pages."""
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import sprite_frames

for folder in ('assets/shovey/sprites', 'assets/shovey-landscape/sprites'):
    path = ROOT / folder / 'atlas.json'
    if not path.is_file():
        continue
    description = json.loads(path.read_text())
    seen = set()
    for page in [description, *description.get('pages', [])]:
        repeated = seen & page['frames'].keys()
        assert not repeated, f'{folder}: sprite on two pages: {sorted(repeated)[0]}'
        seen |= page['frames'].keys()
    if folder == sprite_frames.FOLDER:
        assert (ROOT / folder / 'atlas.frames').read_text() == sprite_frames.render(description), \
            'atlas.frames is stale: run scripts/sprite_frames.py'
    print(f'PASS {folder}: {len(seen)} sprites, each on one page')
