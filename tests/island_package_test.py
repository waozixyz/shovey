#!/usr/bin/env python3
"""Production Lua package client with fake account and transfer boundaries."""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
subprocess.run(['sh', 'tests/run_lua_test.sh', 'island_package_test'], cwd=ROOT, check=True)
