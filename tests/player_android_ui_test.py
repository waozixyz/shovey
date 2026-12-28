"""Drive the current Android player through a disposable, instrumented package.

For the isolated portrait regression, run from the repository root:
flock -w 600 ~/.cache/harmony/moto.lock python3 tests/player_android_ui_test.py \
    --serial ZE2223BQZT --build --apk build/player/moto-board.apk --board-pixels build/player/board.png
"""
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
BOARD_PACKAGE = 'xyz.waozi.shovey.board_pixels_test'
PROBE = 'web_player_probe.lua'
QUESTION = 'Download new levels when they come out?'
DIRECTIONS = ('LEFT', 'UP', 'RIGHT', 'DOWN')
VECTORS = ((-1, 0), (0, -1), (1, 0), (0, 1))


class Android:
    def __init__(self, serial, package=PACKAGE):
        self.package = package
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
        return self.adb('shell', 'run-as', self.package, 'sh', '-c', shlex.quote(script))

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
        assert 'Levels' in frame['labels'] and all(self.target(frame, name) for name in ('back', 'continue'))
        return frame

    @staticmethod
    def target(frame, name):
        return next((item for item in frame['targets'] if item['id'] == name and item['visible']), None)

    def tap(self, name):
        frame = self.wait(lambda frame: self.target(frame, name), f'Missing {name}')
        button = self.target(frame, name)
        self.input('tap', button['x'] + button['w'] / 2, button['y'] + button['h'] / 2)

    def require_focus(self):
        def focused():
            focus = self.adb('shell', 'dumpsys window | grep mCurrentFocus')
            return self.package + '/com.ziran.app.LoveActivity' in focus
        until(focused, 'Android test player lost focus', 5)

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
        self.adb('shell', 'am', 'start', '-W', '-n', self.package + '/com.ziran.app.LoveActivity')
        frame = self.wait(lambda frame: frame['page'] == 'title', 'Android player did not reach the cover', 80)
        density = self.adb('shell', 'wm', 'density').splitlines()[-1]
        self.scale = int(density.rsplit(' ', 1)[-1]) / 160
        windows = self.adb('shell', 'dumpsys', 'window', 'windows')
        active = next(block for block in windows.split('  Window #')[1:]
                      if self.package + '/com.ziran.app.LoveActivity' in block.splitlines()[0])
        bounds = re.search(r'(?:mFrame|frame)=\[(\d+),(\d+)\]\[(\d+),(\d+)\]', active)
        assert bounds, 'Android did not report the player window bounds'
        self.origin = tuple(map(int, bounds.groups()[:2]))
        assert QUESTION not in frame['labels']
        profile = self.target(frame, 'profile')
        assert abs(profile['x'] - 12) <= 2, profile
        assert all('leader' not in item['id'].lower() for item in frame['targets'])
        assert all('Unlock' not in label for label in frame['labels'])
        return frame

    def stop(self):
        self.adb('shell', 'am', 'force-stop', self.package)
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


def verify_apk(apk, package=PACKAGE):
    with ZipFile(apk) as archive:
        atlas_name = 'assets/shovey/sprites/atlas.png'
        assert archive.read('assets/' + atlas_name) == (ROOT / atlas_name).read_bytes()
        receipt = json.loads(archive.read('assets/shovey.json'))
        assert receipt['entry'] == PROBE and receipt['save_identity'] == 'arcade.shovey' and not receipt['island_bundled']
        image = archive.read('assets/app.zx')
        assert image[:4] == b'ZX01' and sha256(image).hexdigest() == receipt['runtime']['sha256']
    sdk = Path(os.environ.get('ANDROID_HOME', Path.home() / 'Android/Sdk'))
    aapt = sdk / 'build-tools/36.0.0/aapt'
    badging = subprocess.check_output([aapt, 'dump', 'badging', apk], text=True)
    assert f"package: name='{package}'" in badging and 'application-debuggable' in badging, badging[:350]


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


def open_editor(device):
    device.key('E')
    assert 'New level' in device.page('editor')['labels']


def check_editor(device):
    open_editor(device)
    device.tap('Levels')
    assert 'Your levels' in device.page('editor_levels')['labels']
    device.capture('editor-levels')
    print('Android editor and saved levels opened with Island hidden', flush=True)


def board_pixels(device, output):
    cover = device.launch()
    device.tap('Level 1' if device.target(cover, 'Level 1') else 'Play')
    frame = device.ready_board(1)
    image = device.capture('classic-board')
    image.save(output)
    check_board(image, frame, device.origin, device.scale)


def check_board(image, frame, origin, scale):
    grid = frame['grid']
    assert scale > 1 and not grid['wide'] and frame['moves'] == 0, (scale, grid, frame['moves'])
    x, y = (round(offset + scale * grid[key]) for offset, key in zip(origin, ('x', 'y')))
    w, h = (round(scale * grid[key]) for key in ('w', 'h'))
    print(f'{image.size} @ {scale} board ({x},{y}) {w}x{h}, cell {frame["cell"]}', flush=True)
    assert w >= .85 * image.width and w * 20 == h * 12
    board = image.crop((x, y, x + w, y + h))
    white = sum(n for n, rgb in board.getcolors(w * h) if min(rgb) >= 245)
    print(f'Near-white pixels {white}/{w*h}', flush=True)
    assert white < .02 * w * h

    # The inner wooden frame touches the terrain on all four sides.
    for box in ((x - 1, y + 5, x, y + h - 5), (x + w, y + 5, x + w + 1, y + h - 5),
                (x + 5, y - 1, x + w - 5, y), (x + 5, y + h, x + w - 5, y + h + 1)):
        edge = image.crop(box)
        count = edge.width * edge.height
        fraction = sum(n for n, rgb in edge.getcolors(count) if rgb == (116, 61, 35)) / count
        print(f'Wood edge {fraction:.1%}', flush=True)
        assert fraction > .95

    # Sample terrain on opposite sides of the board, including the lower pond.
    cell = w // 12

    def tile(column, row):
        return board.crop((column * cell, row * cell, (column + 1) * cell, (row + 1) * cell))

    for column, row, channel in ((2, 3, 1), (10, 17, 1), (6, 17, 2)):
        colors = tile(column, row).getcolors(cell * cell)
        dominant = sum(n for n, rgb in colors if rgb[channel] > max(rgb[:channel] + rgb[channel+1:]) + 8)
        assert dominant > .45 * cell * cell, (column, row, dominant)

    # Compare opaque sprite pixels with the actual atlas at the expected position.
    sprites = ROOT / 'assets/shovey/sprites'
    lines = (sprites / 'atlas.frames').read_text().splitlines()
    entry = next(line for line in lines if line.startswith('portrait/player-up '))
    page, u, v, sw, sh = map(int, entry.split()[1:])
    with Image.open(sprites / lines[page].split()[0]) as atlas:
        sprite = atlas.crop((u, v, u + sw, v + sh)).convert('RGBA').resize((cell, cell), Image.Resampling.NEAREST)
    player = tile(frame['cell'] % 12, frame['cell'] // 12)
    opaque = [(i, j) for i in range(cell) for j in range(cell) if sprite.getpixel((i, j))[3] == 255]
    matches = sum(max(abs(a-b) for a, b in zip(player.getpixel(p), sprite.getpixel(p))) < 10 for p in opaque)
    print(f'Player sprite matches {matches}/{len(opaque)}', flush=True)
    assert len(opaque) > .2 * cell * cell and matches > .8 * len(opaque)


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
    parser.add_argument('--board-pixels', type=Path, metavar='PNG',
                        help='Capture and verify only the starting Classic board on the reserved Moto')
    args = parser.parse_args()
    if args.no_screenshot and not args.profile_only:
        parser.error('--no-screenshot requires --profile-only')
    device = Android(args.serial, BOARD_PACKAGE if args.board_pixels else PACKAGE)
    assert device.adb('get-state').strip() == 'device'
    if args.board_pixels:
        if args.profile_only or args.no_screenshot or args.artwork_only or args.artwork_tour:
            parser.error('--board-pixels runs alone')
        if device.adb('shell', 'getprop', 'ro.serialno').strip() != 'ZE2223BQZT':
            parser.error('--board-pixels requires the reserved Moto')
        if device.adb('shell', 'pm', 'list', 'packages', '-u', device.package).strip():
            parser.error('Disposable package already in use')
    if args.build:
        sys.path.insert(0, str(ROOT / 'scripts'))
        from player import android
        import player
        player.ENTRY = ROOT / 'tests' / PROBE
        abis = device.adb('shell', 'getprop', 'ro.product.cpu.abilist').strip().split(',')
        android(argparse.Namespace(release=False, fdroid=False, gplay=False, bundle=False, offline=False, application_id=device.package,
                                   output=args.apk, abis=abis[0]))
    verify_apk(args.apk, device.package)
    if args.board_pixels:
        device.adb('install', str(args.apk.resolve()))
        try:
            device.adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP')
            device.adb('shell', 'wm', 'dismiss-keyguard')
            board_pixels(device, args.board_pixels)
        finally:
            device.adb('uninstall', device.package)
            assert not device.adb('shell', 'pm', 'list', 'packages', '-u', device.package).strip()
        return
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
