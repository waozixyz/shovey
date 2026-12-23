#!/usr/bin/env python3
"""Exercise the first Island map and verify the bytes in its current guest."""
import hashlib
import json
import mmap
from pathlib import Path
import subprocess

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
MAP_SOURCE = ROOT / 'src/island/lua/island_map.lua'
APPROVAL = ROOT / 'work/island-map-v3'
ART = ROOT / 'assets/shovey-island'
MAP = 'world-map/island-map-portrait.png'
PACKAGE = ROOT / 'build/shovey-island.zx'
DESCRIPTOR = PACKAGE.with_suffix('.json')
PUBLISHED_DESCRIPTOR = ROOT / 'packaging/island.json'
EXPECTED_SHA256 = '8030c8eab981178d229c3b0710783577e33e1d0e4d69251b830fc499669a5ab5'


def digest(path):
    with path.open('rb') as file:
        return hashlib.file_digest(file, 'sha256').hexdigest()


def check_approval():
    source = APPROVAL / 'island-map-v3-portrait-first-30-upward-proposal.png'
    receipt_path = APPROVAL / 'first-30-upward-proposal-receipt.json'
    if source.exists() or receipt_path.exists():
        receipt = json.loads(receipt_path.read_text())
        assert receipt['sha256'] == EXPECTED_SHA256 and receipt['native_dimensions'] == '724x2172'
        prompt = receipt['exact_prompt']
        assert 'Bottom first landing: a small OPEN weathered WOODEN PORT' in prompt
        assert 'Do NOT include the wooden houseboat' in prompt
        assert 'The 30th landing near the top should feel like the route continues upward' in prompt
        assert digest(source) == EXPECTED_SHA256
    assert digest(ART / MAP) == EXPECTED_SHA256
    with Image.open(ART / MAP) as image:
        assert image.size == (724, 2172) and image.format == 'PNG' and image.mode == 'RGB'
    maps = [item for item in json.loads((ART / 'art.json').read_text())['files']
            if item['path'].startswith('world-map/island-map-')]
    assert maps == [dict(path=MAP, depicts='first 30 Island landings climbing upward from the wooden port',
                         sha256=EXPECTED_SHA256)]


def check_package():
    published = PUBLISHED_DESCRIPTOR.read_bytes()
    subprocess.run(['python3', 'scripts/player.py', 'island-package'], cwd=ROOT, check=True)
    assert PUBLISHED_DESCRIPTOR.read_bytes() == published
    descriptor = json.loads(DESCRIPTOR.read_text())
    manifest = json.loads(published)
    assert all(descriptor[key] == manifest[key] for key in ('id', 'name', 'package_id', 'version'))
    assert descriptor['format'] == 'ZX01' and PACKAGE.stat().st_size == descriptor['bytes']
    assert digest(PACKAGE) == descriptor['sha256']
    sample = (ART / MAP).read_bytes()
    with PACKAGE.open('rb') as file, mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as image:
        assert image[:4] == b'ZX01'
        start = image.find(sample)
        assert start >= 0 and image.find(sample, start + len(sample)) == -1
        assert image.find(b'world-map/island-map-portrait.webp') == -1
        assert image.find(b'world-map/island-map-landscape') == -1
    description = subprocess.check_output(['./scripts/ziran.sh', 'inspect', PACKAGE], cwd=ROOT, text=True)
    assert '"name": "hostedCommand"' in description and '"name": "hostedView"' in description


if __name__ == '__main__':
    if not MAP_SOURCE.is_file():
        print('Private Island source unavailable; first-30 map test skipped')
        raise SystemExit(0)
    check_approval()
    subprocess.run(['sh', 'tests/run_lua_test.sh', 'island_campaign_delivery'], cwd=ROOT, check=True)
    check_package()
    print('Island map: 30 upward landings, approved painting bytes and verified current guest descriptor passed')
