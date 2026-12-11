"""Validate editor assets without generating campaign previews or source."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
if len(sys.argv) not in (2, 3):
    raise SystemExit('Usage: prepare_editor_assets.py ASSETS [GENERATED_MODULES]')
subprocess.run([sys.executable, str(ROOT / 'tools/levels/levels.py'), 'validate'], cwd=ROOT, check=True)
