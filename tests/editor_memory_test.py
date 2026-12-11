"""The private editor's memory stays flat while it rereads the full campaign.

Repeated publication updates used to retain every campaign read. Keep changing
real status files for half a minute, verify the rendered status follows them,
and require resident growth below 8 MB.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

from editor_ui_driver import EditorUiDriver, prepare_editor_profile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--binary', type=Path, required=True)
parser.add_argument('--seconds', type=float, default=30.0)
args = parser.parse_args()
assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
assert os.environ.get('HARMONY_DESKTOP_RECOVERY') == '0'


def resident(pid):
    for line in Path(f'/proc/{pid}/status').read_text().splitlines():
        if line.startswith('VmRSS:'):
            return int(line.split()[1]) / 1024
    raise AssertionError('Editor exited')


with tempfile.TemporaryDirectory(prefix='shovey-editor-memory-') as temporary:
    output = Path(temporary)
    profile = output / 'profile'
    drafts = profile / 'backup/editor-drafts'
    for path in (drafts, profile / 'backup/redesign', profile / 'levels', profile / 'bin', output / 'driver'):
        path.mkdir(parents=True, exist_ok=True)
    campaign = (ROOT / 'levels/approved.json').read_text()
    levels = json.loads(campaign)['levels']
    assert len(levels) > 100, 'Memory regression requires the full approved campaign'
    (profile / 'levels/classic.json').write_text(campaign)
    (profile / 'levels/approved.json').write_text(campaign)
    (profile / 'backup/redesign/stuck.txt').write_text('')
    (drafts / 'orientation').write_text('portrait')
    prepare_editor_profile(ROOT, profile)
    binary = profile / 'bin/shovey-level-editor'
    shutil.copy2(args.binary.resolve(), binary)
    environment = {key: value for key, value in os.environ.items() if key not in
                   ('WAYLAND_DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER', 'GDK_DISPLAY')}
    environment.update(SDL_VIDEODRIVER='x11', SDL_AUDIODRIVER='dummy', HARMONY_DESKTOP_RECOVERY='0',
                       SHOVEY_EDITOR_ROOT=str(profile), KRYON_TEST_DRIVER=str(output / 'driver'),
                       XDG_CONFIG_HOME=str(output / 'config'), XDG_DATA_HOME=str(output / 'data'),
                       XDG_CACHE_HOME=str(output / 'cache'))
    with (output / 'app.log').open('w') as log:
        child = subprocess.Popen([str(binary), '1', '--no-auto-publish'], cwd=profile, env=environment,
                                 stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 30
            while True:
                windows = subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)],
                                         capture_output=True, text=True).stdout.split()
                if windows:
                    break
                assert child.poll() is None and time.monotonic() < deadline, (output / 'app.log').read_text()
                time.sleep(.05)
            driver = EditorUiDriver(output / 'driver', child, windows[0])
            assert any(node.get('key') == 'editor-board' for node in driver.nodes())
            time.sleep(3)
            start = resident(child.pid)
            changes = 0
            end_at = time.monotonic() + args.seconds
            while time.monotonic() < end_at:
                changes += 1
                message = f'Level 1: checking · {changes} queued'
                status = drafts / 'publish-status.new'
                status.write_text(message)
                status.replace(drafts / 'publish-status')
                deadline = time.monotonic() + 3
                while not any(message in node.get('label', '') for node in driver.nodes()):
                    assert time.monotonic() < deadline, 'Editor did not reload its publication status'
                    time.sleep(.025)
                time.sleep(.25)
            time.sleep(1)
            growth = resident(child.pid) - start
        finally:
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=10)
assert growth < 8, f'Editor memory grew {growth:.2f} MB over {changes} status changes'
print(f'Editor memory grew {growth:.2f} MB over {changes} rendered status changes with {len(levels)} campaign levels. No screenshots.')
