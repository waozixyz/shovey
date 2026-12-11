"""Verify the released LÖVE player and its chunked Pages transport in Chromium."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from web_artifacts import checked_web, file_name


def main(folder):
    receipt = checked_web(folder)
    name = file_name(receipt['data_package'])
    manifest = json.loads((folder / name).read_text())
    package = name.removesuffix('.json')
    original = receipt['files'][package]
    digest = hashlib.sha256()
    size = 0
    for index, piece in enumerate(manifest['chunks']):
        assert piece['name'] == f'{package}.part-{index:04d}'
        data = (folder / piece['name']).read_bytes()
        assert len(data) == piece['size'] and hashlib.sha256(data).hexdigest() == piece['sha256']
        digest.update(data)
        size += len(data)
    assert size == manifest['size'] == original['bytes']
    assert digest.hexdigest() == manifest['sha256'] == original['sha256']
    environment = dict(os.environ, HARMONY_DESKTOP_RECOVERY='0')
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS',
                'SESSION_MANAGER', 'GDK_DISPLAY', 'SHOVEY_TEST_URL'):
        environment.pop(key, None)
    subprocess.run(['node', ROOT / 'tests/web_release_test.mjs', folder],
                   cwd=ROOT, env=environment, check=True)


if __name__ == '__main__':
    main(Path(sys.argv[1]).resolve())
