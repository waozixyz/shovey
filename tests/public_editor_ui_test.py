"""The actual public editor, real durable drafts, and an offline publication boundary."""
import json
import os
from pathlib import Path
import subprocess
import time

from PIL import Image
from editor_ui_driver import EditorUiDriver

ROOT = Path(__file__).resolve().parents[1]
WORK = Path(os.environ['SHOVEY_PUBLIC_EDITOR_TEST_ROOT'])

def wait(predicate, message, seconds=30):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if result := predicate():
            return result
        time.sleep(.05)
    raise AssertionError(message)

def run():
    assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
    assert os.environ.get('HARMONY_DESKTOP_RECOVERY') == '0'
    blank = ''.join('0c' if x in (0, 11) or y in (0, 19) else
                    '0a' if (x, y) == (6, 4) else '07' if (x, y) == (6, 15) else '00'
                    for y in range(20) for x in range(12))
    def state():
        path = WORK / 'state.json'
        return json.loads(path.read_text()) if path.exists() else {}
    def board():
        path = WORK / 'board.hex'
        return path.read_text() if path.exists() else ''
    saved = ''
    for turn in range(2):
        driver_dir = WORK / f'driver-{turn}'
        driver_dir.mkdir()
        for name in ('state.json', 'board.hex'):
            (WORK / name).unlink(missing_ok=True)
        environment = os.environ | {'KRYON_TEST_DRIVER': str(driver_dir), 'SDL_VIDEODRIVER': 'x11',
            'XDG_DATA_HOME': str(WORK / 'data'), 'XDG_CONFIG_HOME': str(WORK / 'config'),
            'XDG_CACHE_HOME': str(WORK / 'cache')}
        with (WORK / f'public-ui-{turn}.log').open('w') as log:
            child = subprocess.Popen([str(ROOT / 'build/public-editor-ui-test')], cwd=ROOT,
                                     env=environment, stdout=log, stderr=subprocess.STDOUT)
            try:
                window = wait(lambda: subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)],
                    capture_output=True, text=True).stdout.split(), 'No public editor private window')[0]
                driver = EditorUiDriver(driver_dir, child, window)
                wait(lambda: state().get('page') == 'editor', 'Editor did not initialize')
                wait(lambda: any(n.get('kind') == 'button' and n.get('label') == 'Classic' and
                    not n.get('disabled') for n in driver.nodes()), 'Private drafts did not initialize')
                assert board() == blank, 'Public entry prefilled a campaign board'
                assert state()['id'] == 0 and state()['count'] == turn, state()
                shot = WORK / f'public-blank-{turn}.png'
                subprocess.run(['import', '-window', window, str(shot)], check=True)
                with Image.open(shot).convert('RGB') as pixels:
                    assert sum(high - low for low, high in pixels.getextrema()) > 120
                driver.press('Levels')
                nodes = driver.nodes()
                assert not any('Story' in n.get('label', '') or '/levels/' in n.get('label', '') for n in nodes), 'Campaign action remains accessible'
                assert any(n.get('label') == 'New level' for n in nodes)
                if turn:
                    driver.press('Level 1')
                    wait(lambda: state().get('id') == 1, 'Saved own draft did not reopen')
                    assert board() == saved, 'Saved own draft changed after restarting'
                    driver.press(key='assets/shovey/controls/levels.png')
                driver.press('New level')
                wait(lambda: state().get('page') == 'editor', 'New level did not open edition choice')
                driver.press('Classic')
                wait(lambda: state().get('id') == turn + 1, 'New level did not save')
                assert board() == blank, 'New level copied an existing board'
                if turn:
                    print('Public editor: blank creation, creator-only list, real durable save/reopen and offline publication passed')
                    continue
                driver.press('Mossy floor')
                area = next(n for n in driver.nodes() if n.get('key') == 'editor-board')
                x, y = area['x'] + area['width'] * .5, area['y'] + area['height'] * .5
                subprocess.run(['xdotool', 'mousemove', '--window', window, str(int(x)), str(int(y)), 'click', '1'], check=True)
                wait(lambda: board() != blank, 'Painting did not change authored board')
                wait(lambda: state().get('proof') in ('s', 'p'), 'Authored board did not receive solver proof', seconds=60)
                saved = board()
                driver.press(key='assets/shovey/controls/levels.png')
                driver.press('Publish')
                driver.press('New collection')
                driver.press('□ 1')
                driver.press('Publish')
                callback = WORK / 'fake-publish.json'
                wait(callback.exists, 'Publish did not reach the offline callback')
                request = json.loads(callback.read_text())
                assert request.get('operation') == 'publish' and 'document' in request, request
                assert len(request['document']['levels']) == 1
                wait(lambda: any(n.get('label') == 'Published.' for n in driver.nodes()), 'Publish response did not reach UI')
                wait(lambda: list((WORK / 'data').rglob('level-record.*.json')), 'No durable private records saved')
            finally:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=10)
