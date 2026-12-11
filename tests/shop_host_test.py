#!/usr/bin/env python3
"""Check production shop routing, UTC rewards, and the exposed artwork."""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


if __name__ == '__main__':
    subprocess.run(['sh', 'tests/shop_host_test.sh'], cwd=ROOT, check=True)
