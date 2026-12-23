#!/usr/bin/env python3
"""Check an explicit private ZX01 build and run it in the current Island host."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bundle', type=Path, required=True)
    parser.add_argument('--descriptor', type=Path, help='Compiled descriptor beside the bundle by default')
    parser.add_argument('--bundled', action='store_true', help='Also check included-byte ownership and offline access')
    parser.add_argument('--campaign', action='store_true', help='Replay all 30 authored Island routes')
    args = parser.parse_args()
    bundle = args.bundle.resolve(strict=True)
    descriptor = (args.descriptor or bundle.with_suffix('.json')).resolve(strict=True)
    receipt = json.loads(descriptor.read_text())
    assert receipt['id'] == 'arcade.shovey-island' and receipt['name'] == 'shovey-island', receipt
    assert receipt['package_id'] == 'xyz.waozi.shovey-island' and receipt['format'] == 'ZX01', receipt
    assert bundle.stat().st_size == receipt['bytes'], receipt
    with bundle.open('rb') as stream:
        assert stream.read(4) == b'ZX01', bundle
        stream.seek(0)
        assert hashlib.file_digest(stream, 'sha256').hexdigest() == receipt['sha256'], bundle
    print(f"Verified {receipt['bytes']} authored Island bytes against their current build descriptor", flush=True)

    tests = ['island_unlock_test']
    if args.bundled or not args.campaign:
        tests.append('island_package_test')
    if args.campaign:
        tests.append('island_campaign_delivery')
    subprocess.run(['sh', 'tests/run_lua_test.sh', *tests], cwd=ROOT, check=True)
    mode = 'campaign' if args.campaign else 'level-one'
    subprocess.run(['sh', 'tests/island_guest_delivery.sh', bundle, descriptor, mode], cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
