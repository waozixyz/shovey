"""Validate the public campaign and prepare board previews."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]

def prepare(assets, generated=None):
    tool = str(ROOT / 'tools/levels/levels.py')
    subprocess.run([sys.executable, tool, 'validate'], cwd=ROOT, check=True)
    subprocess.run([sys.executable, tool, 'previews', '--output', str(assets)], cwd=ROOT, check=True)

if __name__ == '__main__':
    if len(sys.argv) not in (2, 3):
        raise SystemExit('Usage: prepare_assets.py ASSETS [GENERATED_MODULES]')
    prepare(Path(sys.argv[1]).resolve())
