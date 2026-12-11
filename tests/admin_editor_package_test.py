"""Check the public authoring archive, independently of the developer workspace."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import time
import tempfile

from editor_ui_driver import EditorUiDriver

ROOT = Path(__file__).resolve().parents[1]
archive = Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / 'build/admin-editor/shovey-level-editor-linux-x86_64.tar.gz').resolve()
output = Path(tempfile.mkdtemp(prefix='shovey-admin-editor-'))
extract = output / 'extracted'
if extract.exists():
    shutil.rmtree(extract)
extract.mkdir(parents=True)
with tarfile.open(archive) as package:
    for member in package.getmembers():
        path = Path(member.name)
        assert not path.is_absolute() and '..' not in path.parts and not member.issym() and not member.islnk()
        assert not any(word in member.name.lower() for word in ('original', '.env', 'editor-publish', 'private-editor'))
    package.extractall(extract, filter='data')
profile = extract / 'shovey-level-editor'
manifest = json.loads((profile / 'manifest.json').read_text())
assert set(manifest['files']) == {str(path.relative_to(profile)) for path in profile.rglob('*')
                                  if path.is_file() and path.name != 'manifest.json'}
for name, digest in manifest['files'].items():
    with (profile / name).open('rb') as stream:
        assert hashlib.file_digest(stream, 'sha256').hexdigest() == digest, name
assert not (profile / 'build/solver/fingerprint').exists()
assert not any(path.suffix in ('.zi', '.lua', '.ts', '.tsx', '.zx') for path in profile.rglob('*'))
story = json.loads((profile / 'levels/classic.json').read_text())
assert len(story['levels']) == 2 and story['levels'][0]['solution'] == '203'
assert not (profile / 'backup/editor-publish.json').exists()
spec = importlib.util.spec_from_file_location('packaged_actions', profile / 'scripts/editor_actions.py')
actions = importlib.util.module_from_spec(spec)
spec.loader.exec_module(actions)
level = story['levels'][0]
board = actions.board_hex(level)
assert actions.verify_route(1, board, '203')
# Offline approval stores the authored board without any publisher configuration.
drafts = profile / 'backup/editor-drafts'
(drafts / '001.approval-request').write_text(board + '\n203')
(drafts / '001.approved').write_text(board)
actions.approve(1)
assert json.loads((profile / 'levels/approved.json').read_text())['levels'][0]['cells'] == level['cells']
assert (drafts / 'publish-status').read_text() == 'Approved'
assert actions.proven_variations(1, board, '203'), 'The packaged solver cannot find variations of its own starter puzzle'

assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
assert os.environ.get('HARMONY_DESKTOP_RECOVERY') == '0'
driver_folder = output / 'driver'
driver_folder.mkdir()
environment = {k: v for k, v in os.environ.items() if k not in ('WAYLAND_DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER', 'GDK_DISPLAY', 'SHOVEY_EDITOR_ROOT')}
environment.update(SDL_VIDEODRIVER='x11', SDL_AUDIODRIVER='dummy', HARMONY_DESKTOP_RECOVERY='0',
                   KRYON_TEST_DRIVER=str(driver_folder), XDG_CONFIG_HOME=str(output / 'config'),
                   XDG_DATA_HOME=str(output / 'data'), XDG_CACHE_HOME=str(output / 'cache'))
with (output / 'app.log').open('w') as log:
    child = subprocess.Popen([str(profile / 'run.sh')], cwd=output, env=environment, stdout=log, stderr=subprocess.STDOUT)
    try:
        for attempt in range(300):
            windows = subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)], capture_output=True, text=True).stdout.split()
            if windows:
                break
            assert child.poll() is None
            time.sleep(.05)
        assert windows
        driver = EditorUiDriver(driver_folder, child, windows[0])
        nodes = driver.nodes()
        assert any(node.get('key') == 'editor-board' for node in nodes)
        assert any(node.get('sprite', '').startswith('player-') for node in nodes), 'Packaged board artwork is missing'
        assert (drafts / 'place').read_text().strip() == '1'
        driver.press('Play')
        subprocess.run(['xdotool', 'windowfocus', windows[0], 'key', '--window', windows[0],
                        'Up', 'Down', 'Right'], check=True)
        deadline = time.monotonic() + 5
        while not any(node.get('label', '').startswith('Won · 3 actions') for node in driver.nodes()):
            assert time.monotonic() < deadline, 'Packaged native editor did not win its starter puzzle'
            time.sleep(.05)
        subprocess.run(['import', '-window', windows[0], str(output / 'editor.png')], check=True)
    finally:
        child.terminate()
        child.wait(timeout=10)
print('Admin editor: clean archive, fresh puzzle, local approval, solver variations and native UI passed')
