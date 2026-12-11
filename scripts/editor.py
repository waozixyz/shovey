#!/usr/bin/env python3
"""Build or launch the Lua developer editor with the current Ziran compiler."""
import argparse
import os
from pathlib import Path
import subprocess

from player import compiler

ROOT = Path(__file__).resolve().parents[1]


def build(admin=False, output=None):
    binary = output or ROOT / 'build' / ('shovey-admin-editor' if admin else 'shovey-level-editor')
    binary.parent.mkdir(parents=True, exist_ok=True)
    entry = ROOT / 'tools/editor' / ('admin.lua' if admin else 'editor.lua')
    image = binary.with_suffix('.zx')
    subprocess.run([str(compiler()), 'build', str(entry), '-o', str(image)], cwd=ROOT, check=True)
    subprocess.run([str(compiler()), 'build', str(image), '--sdk-from', str(entry),
                    '--target', 'native', '-o', str(binary)], cwd=ROOT, check=True)
    print(f'Built {binary} from {entry.relative_to(ROOT)}')
    return binary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('build', 'run'))
    parser.add_argument('--admin', action='store_true')
    parser.add_argument('--output', type=Path)
    args, extra = parser.parse_known_args()
    binary = build(args.admin, args.output)
    if args.command == 'run':
        os.chdir(ROOT)
        os.execv(binary, [str(binary), *extra])
    if extra:
        parser.error('Unexpected arguments: ' + ' '.join(extra))


if __name__ == '__main__':
    main()
