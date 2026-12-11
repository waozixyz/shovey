#!/usr/bin/env python3
"""Stage the public files consumed by the current Lua browser player."""
from pathlib import Path
import shutil
from player_assets import stage

root = Path(__file__).resolve().parents[1]
assets = root / "build/web-assets"
if assets.exists():
    shutil.rmtree(assets)
stage(assets)
print(f"Staged current public browser assets at {assets}")
