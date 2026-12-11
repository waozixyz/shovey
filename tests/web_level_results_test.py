#!/usr/bin/env python3
"""Run the Chromium results assertions against the current Love player."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def fingerprint(directory):
    files = {}
    for path in sorted(directory.rglob('*')):
        if path.is_file():
            with path.open('rb') as stream:
                files[path.relative_to(directory)] = hashlib.file_digest(stream, 'sha256').hexdigest()
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--web-root', type=Path, help='Current web player probe output, or build a fresh probe')
    parser.add_argument('--chromium', help='Chromium executable')
    parser.add_argument('--startup-only', action='store_true')
    args = parser.parse_args()
    environment = dict(os.environ)
    if args.chromium:
        environment['CHROMIUM'] = args.chromium
    if args.startup_only:
        environment['WEB_RESULTS_STARTUP_ONLY'] = '1'
    if args.web_root:
        web = args.web_root.resolve(strict=True)
        before = fingerprint(web)
        assert Path('index.html') in before, 'The probe web root must contain index.html'
        environment['WEB_PLAYER_PROBE'] = str(web)
        subprocess.run(['node', 'tests/web_level_results_test.mjs'], env=environment, cwd=ROOT, check=True)
        assert fingerprint(web) == before, 'The web artifact changed during the test'
    else:
        subprocess.run(['sh', 'tests/run_web_player_probe.sh', 'web_level_results_test'],
                       env=environment, cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
