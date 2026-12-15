#!/usr/bin/env python3
"""Check Island isolation against the hosted descriptors and the real Lua player."""
import hashlib
import json
from pathlib import Path
import re
import sys
import tempfile
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import player


declaration = json.loads((ROOT / 'apps.json').read_text())
local = []
external = []
for app in declaration['apps']:
    descriptor = json.loads((ROOT / app['manifest']).read_text())
    if app.get('external'):
        external.append((app, descriptor))
    else:
        local.append(descriptor['id'])
        assert descriptor['runtime']['format'] == 'ZX02'
        assert (ROOT / descriptor['source']).is_file()
assert local == ['arcade.shovey', 'arcade.shovey-editor']
((island, published),) = external
assert island['enabled'] is False and island['manifest'] == 'packaging/island.json'
assert island['standalone_bundle'] == 'shovey-island.zx'
assert published['id'] == 'arcade.shovey-island'
assert published['package_id'] == 'xyz.waozi.shovey-island'
assert published['bytes'] > 0 and re.fullmatch('[a-f0-9]{64}', published['sha256'])
assert published['version'] and 'source' not in published and 'assets' not in published
compiled = ROOT / 'packaging/compiled' / island['standalone_bundle']
assert compiled.stat().st_size == published['bytes']
with compiled.open('rb') as stream:
    assert hashlib.file_digest(stream, 'sha256').hexdigest() == published['sha256']
for key in ('portrait', 'landscape', 'logo'):
    assert (ROOT / island['cover'][key]).is_file()


def reject(folder):
    try:
        player.checked_collection(folder)
    except ValueError:
        return
    raise AssertionError('A public player accepted a bundled Island package')


# The standalone player delivers Island separately. Even a matching ZIP digest
# cannot authorize a private guest or a receipt from the old bundled edition.
with tempfile.TemporaryDirectory(prefix='shovey-island-catalog-') as temp:
    folder = Path(temp)
    with patch.object(player, 'OUT', folder):
        player.collection()
    receipt = player.checked_collection(folder)
    assert receipt['id'] == declaration['id'] and receipt['entry'] == 'main.lua'
    assert receipt['island_bundled'] is False
    archive = folder / 'shovey-assets.zip'
    with ZipFile(archive) as assets:
        names = assets.namelist()
        assert not any('island' in name.lower() or name.startswith(('src/', 'assets/paid/')) for name in names)
        for cover in ('portrait.jpg', 'landscape.jpg', 'logo.png'):
            assert f'assets/player/shovey-{cover}' in names
        assert not any(name.startswith('assets/player/shovey-editor-') for name in names)
    manifest = folder / 'shovey.json'
    manifest.write_text(json.dumps(dict(receipt, island_bundled=True)))
    reject(folder)
    with ZipFile(archive, 'a') as assets:
        assets.write(folder / 'shovey.zx', 'assets/paid/' + island['standalone_bundle'])
    manifest.write_text(json.dumps(dict(receipt, assets_sha256=player.digest(archive))))
    reject(folder)
    assert json.loads((ROOT / island['manifest']).read_text()) == published
print('Hosted catalog and public Lua archive exclude Island, including stale and repacked payloads')
