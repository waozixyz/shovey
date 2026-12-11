"""Drive the current Android player through a disposable, instrumented package."""
import argparse
from hashlib import sha256
from io import BytesIO
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time
from zipfile import ZipFile

from PIL import Image

from native_player_ui import CONTROLS, ROOT, SETTINGS, checkpoint, until

PACKAGE = 'xyz.waozi.shovey.lua_test'
PROBE = 'web_player_probe.lua'
QUESTION = 'Download new levels when they come out?'
DIRECTIONS = ('LEFT', 'UP', 'RIGHT', 'DOWN')
VECTORS = ((-1, 0), (0, -1), (1, 0), (0, 1))


class Android:
    def __init__(self, serial):
        self.command = ['adb', '-s', serial]
        self.path = None
        self.scale = None
        self.origin = None

    def adb(self, *args, binary=False, check=True):
        result = subprocess.run([*self.command, *args], capture_output=True, text=not binary, timeout=45)
        error = result.stderr.decode(errors='replace') if binary else result.stderr
        unavailable = (f"device '{self.command[-1]}' not found", 'device offline')
        if result.returncode and error.strip().removeprefix('adb: ').removeprefix('error: ') in unavailable:
            subprocess.run([*self.command, 'wait-for-device'], capture_output=True, check=True, timeout=35)
            result = subprocess.run([*self.command, *args], capture_output=True, text=not binary, timeout=45)
        if check and result.returncode:
            raise RuntimeError(f'adb {args[0]} failed: {result.stderr}')
        return result.stdout

    def remote(self, script):
        return self.adb('shell', 'run-as', PACKAGE, 'sh', '-c', shlex.quote(script))

    def record(self, name):
        if self.path is None:
            path = self.remote('find files -name test-frame.json -print 2>/dev/null || true').strip()
            if not path:
                return ''
            self.path = Path(path).parent
        path = shlex.quote(str(self.path / name))
        return self.remote(f'if test -f {path}; then cat {path}; fi').strip()

    def frame(self):
        try:
            return json.loads(self.record('test-frame.json'))
        except json.JSONDecodeError:
            return {}

    def wait(self, condition, description, timeout=35):
        def observe():
            frame = self.frame()
            return frame if frame and condition(frame) else None
        return until(observe, lambda: f'{description}. Last frame: {self.describe()}', timeout)

    def describe(self):
        frame = self.frame()
        return {key: frame.get(key) for key in ('page', 'level', 'moves', 'labels')}

    def page(self, name):
        return self.wait(lambda frame: frame['page'] == name, f'Expected {name}')

    def level_list(self):
        frame = self.page('levels')
        assert 'Levels' in frame['labels'] and all(self.target(frame, name) for name in ('back', 'continue', 'world-map'))
        return frame

    @staticmethod
    def target(frame, name):
        return next((item for item in frame['targets'] if item['id'] == name and item['visible']), None)

    def tap(self, name):
        frame = self.wait(lambda frame: self.target(frame, name), f'Missing {name}')
        button = self.target(frame, name)
        self.input('tap', button['x'] + button['w'] / 2, button['y'] + button['h'] / 2)

    def require_focus(self):
        focus = self.adb('shell', 'dumpsys window windows | grep mCurrentFocus')
        assert PACKAGE + '/com.ziran.app.LoveActivity' in focus, 'Android test player lost focus'

    def input(self, verb, *coordinates):
        self.require_focus()
        points = [str(round(self.origin[axis % 2] + value * self.scale))
                  for axis, value in enumerate(coordinates)]
        self.adb('shell', 'input', verb, *points, *(['210'] if verb == 'swipe' else []))
        if verb == 'swipe':
            # One drag can move several cells. ADB may return while the game
            # is still rendering an earlier step, whose save is transient.
            x, y = coordinates[-2:]
            self.wait(lambda frame: not frame['mouse']['target'] and
                      abs(frame['mouse']['x'] - x) < 1 and abs(frame['mouse']['y'] - y) < 1,
                      'The player did not reach the swipe endpoint')

    def key(self, name):
        self.require_focus()
        self.adb('shell', 'input', 'keyevent', 'KEYCODE_' + name)

    def launch(self):
        self.adb('shell', 'am', 'start', '-W', '-n', PACKAGE + '/com.ziran.app.LoveActivity')
        frame = self.wait(lambda frame: frame['page'] == 'title', 'Android player did not reach the cover', 80)
        density = self.adb('shell', 'wm', 'density').splitlines()[-1]
        self.scale = int(density.rsplit(' ', 1)[-1]) / 160
        windows = self.adb('shell', 'dumpsys', 'window', 'windows')
        active = next(block for block in windows.split('  Window #')[1:]
                      if PACKAGE + '/com.ziran.app.LoveActivity' in block.splitlines()[0])
        bounds = re.search(r'(?:mFrame|frame)=\[(\d+),(\d+)\]\[(\d+),(\d+)\]', active)
        assert bounds, 'Android did not report the player window bounds'
        self.origin = tuple(map(int, bounds.groups()[:2]))
        assert QUESTION not in frame['labels']
        profile = self.target(frame, 'profile')
        assert abs(frame['w'] - profile['x'] - profile['w'] - 12) <= 2, profile
        assert all('leader' not in item['id'].lower() for item in frame['targets'])
        assert all('Unlock' not in label for label in frame['labels'])
        return frame

    def stop(self):
        self.adb('shell', 'am', 'force-stop', PACKAGE)
        if self.path is not None:
            self.remote('rm -f ' + shlex.quote(str(self.path / 'test-frame.json')))

    def capture(self, tag):
        last_inset = 'incomplete PNG over ADB'

        def capture_frame():
            nonlocal last_inset
            frame = self.frame()
            if not frame:
                return None
            self.require_focus()
            data = self.adb('exec-out', 'screencap', '-p', binary=True)
            # A disconnected ADB stream can end without reporting an exit failure.
            if not data.endswith(b'IEND\xaeB`\x82'):
                return None
            image = Image.open(BytesIO(data)).convert('RGB')
            safe = frame['safe']
            top = max(0, round(self.origin[1] + safe['y'] * self.scale) - 1)
            bottom = min(image.height, round(self.origin[1] + (safe['y'] + safe['h']) * self.scale) + 1)
            for name, y1, y2 in (('camera', 0, top), ('navigation', bottom, image.height)):
                if y2 <= y1:
                    continue
                inset = image.crop((0, y1, image.width, y2))
                black = sum(count for count, color in inset.getcolors(inset.width * inset.height) if max(color) <= 3)
                fraction = black / (inset.width * inset.height)
                if fraction <= .95:
                    last_inset = f'{name} inset at {y1}:{y2} was {fraction:.1%} black'
                    return None
            return image

        return until(capture_frame, lambda: f'{tag}: {last_inset}', 30)

    def save(self, frame):
        expected = frame['level'], frame['cell'], frame['moves']

        def durable():
            data = self.record('local.campaign').encode()
            if data:
                state = checkpoint(data)[2]
                position = int(state[2:4], 16), int(state[4:6], 16), int(state[12:20], 16)
                if position == expected:
                    return data

        return until(durable, f'Android checkpoint did not persist {expected}')

    def ready_board(self, level):
        frame = self.wait(lambda frame: frame['page'] == 'play' and frame['level'] == level and frame['grid'],
                          f'Missing board {level}')
        for _ in range(9):
            modal = next((name for name in ('Not now', 'Swipe and tap', 'guide-continue')
                          if self.target(frame, name)), None)
            if modal is None:
                break
            topic = frame['topic']
            self.tap(modal)
            frame = self.wait(lambda frame: not self.target(frame, modal) or frame['topic'] != topic,
                              f'{modal} was not dismissed')
        frame = self.wait(lambda frame: frame['page'] == 'play' and frame['level'] == level and frame['topic'] < 0
                          and frame['atlas'] > 100 and frame['drewPlayer'],
                          'The redesigned atlas did not draw a full board with Shovey')
        assert not any('/sprites/' in path and not path.endswith('/sprites/atlas.png') for path in frame['art'])
        back = self.target(frame, CONTROLS + 'back.png')
        assert 0 <= back['y'] - frame['safe']['y'] < 16, (back, frame['safe'])
        return frame

    def move(self, method, action):
        before = self.frame()
        previous_save = self.record('local.campaign').encode()
        for index in range(4):
            action(index)
            try:
                frame = self.wait(lambda frame: frame['page'] == 'play' and frame['level'] == before['level']
                                  and not frame['sliding'] and frame['moves'] > before['moves'], 'Direction did not move', 2)
            except AssertionError:
                continue
            assert frame['cell'] != before['cell']
            assert self.save(frame) != previous_save
            return frame
        raise AssertionError(f'Android {method} did not move Shovey from cell {before["cell"]}. {self.describe()}')


def verify_apk(apk):
    with ZipFile(apk) as archive:
        atlas_name = 'assets/shovey/sprites/atlas.png'
        assert archive.read('assets/' + atlas_name) == (ROOT / atlas_name).read_bytes()
        receipt = json.loads(archive.read('assets/shovey.json'))
        assert receipt['entry'] == PROBE and receipt['save_identity'] == 'arcade.shovey' and not receipt['island_bundled']
        image = archive.read('assets/app.zx')
        assert image[:4] == b'ZX02' and sha256(image).hexdigest() == receipt['runtime']['sha256']
    sdk = Path(os.environ.get('ANDROID_HOME', Path.home() / 'Android/Sdk'))
    aapt = sdk / 'build-tools/36.0.0/aapt'
    badging = subprocess.check_output([aapt, 'dump', 'badging', apk], text=True)
    assert f"package: name='{PACKAGE}'" in badging and 'application-debuggable' in badging, badging[:350]


def artwork_tour(device, levels):
    kinds = {}
    for raw in levels:
        entry = raw | raw.get('engine_variant', {})
        cells = set()
        for layer in ('cells', 'tiles', 'decorations'):
            encoded = ''.join(entry.get(layer, ['00' * 12] * 20))
            cells.update(int(encoded[i:i + 2], 16) for i in range(0, len(encoded), 2))
        kinds[entry['number']] = cells
    required = set().union(*kinds.values())
    selected, covered = [1], set(kinds[1])
    while required - covered:
        target = max(kinds, key=lambda level: len(kinds[level] - covered))
        selected.append(target)
        covered.update(kinds[target])
    save = device.record('local.campaign')
    assert save.startswith('C6') and device.path is not None
    device.stop()
    marks = '1' * (len(levels) - 1) + '0' * (1001 - len(levels))
    unlocked = f'C6{len(levels):04x}' + marks + save[1006:]
    path = shlex.quote(str(device.path / 'local.campaign'))
    device.remote(f'printf %s {shlex.quote(unlocked)} > {path}')
    device.launch()
    device.tap('levels')
    observed = set()
    for target in sorted(selected):
        for _ in range(90):
            frame = device.level_list()
            cards = {}
            for item in frame['targets']:
                if not item['id'].startswith('level-'):
                    continue
                # The scrollbar clips the right edge of the last column. Tap
                # only when the card's actual center lies inside its hit box.
                x, y = item['rawX'] + item['rawW'] / 2, item['rawY'] + item['rawH'] / 2
                if (item['x'] + 8 < x < item['x'] + item['w'] - 8 and
                        item['y'] + 8 < y < item['y'] + item['h'] - 8):
                    cards[int(item['id'][6:])] = (x, y)
            if target in cards:
                break
            assert cards
            start, end = (.78, .28) if target > max(cards) else (.28, .78)
            x, y = frame['w'] / 2, frame['h'] * end
            device.input('swipe', x, frame['h'] * start, x, y)
            scrolled = device.wait(lambda current: current['page'] != 'levels' or current['targets'] != frame['targets'],
                                   f'Level list did not scroll towards Level {target}')
            assert scrolled['page'] == 'levels', f'Scrolling opened Level {scrolled["level"]}'
        else:
            raise AssertionError(f'Could not expose Level {target}')
        device.input('tap', *cards[target])
        device.save(device.ready_board(target))
        device.capture(f'level-{target}')
        observed.update(kinds[target])
        print(f'Android artwork Level {target} opened with one tap and saved', flush=True)
        device.key('BACK')
    assert observed == required
    device.level_list()
    device.key('BACK')
    device.page('title')
    print(f'Android artwork tour captured {len(selected)} boards across all {len(required)} tile kinds', flush=True)


def exercise(device, args):
    cover = device.launch()
    if not args.no_screenshot:
        device.capture('title')
    device.tap('profile')
    device.wait(lambda frame: frame['page'] == 'profile' and any(
        'Sign in' in item['name'] or 'Create account' in item['name'] for item in frame['profileControls']),
        'Guest Profile did not offer account access')
    device.key('BACK')
    device.page('title')
    print('Android title, guest Profile and native Back passed', flush=True)
    if args.profile_only:
        return

    levels = json.loads((ROOT / 'levels/approved.json').read_text())['levels']
    action = 'Level 1' if device.target(cover, 'Level 1') else 'Play'
    device.tap(action)
    fresh = device.ready_board(1)
    device.capture('classic-level')
    device.move('D-pad', lambda direction: device.key('DPAD_' + DIRECTIONS[direction]))
    if not args.artwork_only:
        grid = fresh['grid']
        cx, cy = grid['x'] + grid['w'] / 2, grid['y'] + grid['h'] / 2
        def swipe(direction):
            dx, dy = VECTORS[direction]
            device.input('swipe', cx, cy, cx + dx * 90, cy + dy * 90)

        device.move('swipe', swipe)
        device.tap(SETTINGS)
        device.page('settings')
        device.tap('Movement pad')
        device.tap('close-settings')
        pad = device.wait(lambda frame: frame['page'] == 'play' and frame['pad'], 'Movement pad never drew')['pad']
        cx, cy, third = pad['x'] + pad['size'] / 2, pad['y'] + pad['size'] / 2, pad['size'] / 3
        def touch_pad(direction):
            dx, dy = VECTORS[direction]
            device.input('tap', cx + dx * third, cy + dy * third)

        moved = device.move('movement pad', touch_pad)
        saved = device.save(moved)
        device.capture('movement-pad')
        for _ in range(3):
            device.key('BACK')
            device.page('title')
            device.tap('Level 1')
            actual = device.ready_board(1)
            assert device.save(actual) == saved
            time.sleep(.6)
            assert device.page('play')['moves'] == moved['moves']
        device.key('BACK')
        device.page('title')
        device.tap('levels')
        device.level_list()
        device.tap('world-map')
        world = device.page('map')
        assert world['mapLevel'] == 1
        assert any('/world-map/continuous-' in name and name.endswith('.webp') for name in world['art'])
        artwork = device.capture('classic-map')
        area = (artwork.width // 5, artwork.height // 4, 4 * artwork.width // 5, 3 * artwork.height // 4)
        assert artwork.crop(area).getcolors(200) is None, 'World Map painting is missing on screen'
        device.key('BACK')
        device.level_list()
        device.key('BACK')
        device.page('title')
        device.tap('Level 1')
        assert device.save(device.ready_board(1)) == saved
        device.key('BACK')
        device.page('title')
        device.stop()
        device.launch()
        device.tap('Level 1')
        assert device.save(device.ready_board(1)) == saved
        device.tap(CONTROLS + 'restart.png')
        reset = device.wait(lambda frame: frame['page'] == 'play' and frame['moves'] == 0,
                            'Restart did not reset the board')
        device.save(reset)
        for step, direction in enumerate(levels[0]['solution'], 1):
            grid = device.frame()['grid']
            device.key('DPAD_' + DIRECTIONS[(int(direction) + (3 if grid['wide'] else 0)) % 4])
            frame = device.wait(lambda frame: not frame['sliding'] and frame['moves'] == step,
                                f'Missing solution move {step}')
            device.save(frame)
        device.wait(lambda frame: 'Level 1 complete' in frame['labels'], 'Winning result missing')
        device.capture('level-complete')
        device.tap('Next')
        device.save(device.ready_board(2))
        device.capture('level-two')
        print('Android D-pad keys, touch swipe, movement pad, three Back cycles, resume and all 51 moves passed', flush=True)
    device.key('BACK')
    device.page('title')
    if args.artwork_tour or args.artwork_only:
        artwork_tour(device, levels)
    check_editor(device)


def check_editor(device):
    device.tap('next-cover')
    editor = device.wait(lambda frame: device.target(frame, 'Open'), 'Editor cover did not open')
    assert not any('Unlock' in label for label in editor['labels'])
    device.tap('Open')
    assert 'New level' in device.page('editor')['labels']
    device.tap('Levels')
    assert 'Your levels' in device.page('editor_levels')['labels']
    device.capture('editor-levels')
    print('Android editor and saved levels opened with Island hidden', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--build', action='store_true', help='Build the current probe APK before installing it')
    parser.add_argument('--artwork-tour', action='store_true',
                        help='Render representative levels covering every approved tile kind')
    parser.add_argument('--artwork-only', action='store_true',
                        help='Run the artwork and editor checks without replaying the solution')
    parser.add_argument('--profile-only', action='store_true',
                        help='Check startup, Profile and Android Back without opening Classic')
    parser.add_argument('--no-screenshot', action='store_true',
                        help='Run the profile-only checks without capturing phone pixels')
    args = parser.parse_args()
    if args.no_screenshot and not args.profile_only:
        parser.error('--no-screenshot requires --profile-only')
    device = Android(args.serial)
    assert device.adb('get-state').strip() == 'device'
    if args.build:
        sys.path.insert(0, str(ROOT / 'scripts'))
        from player import android
        import player
        player.ENTRY = ROOT / 'tests' / PROBE
        abis = device.adb('shell', 'getprop', 'ro.product.cpu.abilist').strip().split(',')
        android(argparse.Namespace(release=False, gplay=False, bundle=False, application_id=PACKAGE,
                                   output=args.apk, abis=abis[0]))
    verify_apk(args.apk)
    device.adb('install', '-r', str(args.apk.resolve()))
    try:
        device.adb('shell', 'pm', 'clear', PACKAGE)
        device.adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP')
        device.adb('shell', 'wm', 'dismiss-keyguard', check=False)
        exercise(device, args)
    finally:
        device.stop()


if __name__ == '__main__':
    main()
