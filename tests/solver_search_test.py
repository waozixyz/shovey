#!/usr/bin/env python3
"""Run the original bounded greedy-search regression; Lua replays its route."""
import argparse
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    board = json.loads((ROOT / 'tests/fixtures/spare-crates.json').read_text())['board']
    binary = Path(os.environ.get('SHOVEY_SOLVER', ROOT / 'build/shovey-solve-classic'))
    result = subprocess.run([str(binary.resolve()), 'solve', '--seconds', '15',
                             '--only', 'greedy', '--max-mb', '128', board],
                            cwd=ROOT, text=True, capture_output=True, timeout=25)
    assert result.returncode == 0, ('the solver solves the spare-crate board: ' + result.stderr)
    route = result.stdout.strip()
    assert route and all(step in '0123ft' for step in route), 'solver returns an actual route'
    args.output.write_text(json.dumps({'board': board, 'route': route}), encoding='utf-8')

if __name__ == '__main__':
    main()
