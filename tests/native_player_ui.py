"""Drive the unpacked player and a separately instrumented copy on private Xvfb."""
import argparse
from contextlib import ExitStack, contextmanager
from io import BytesIO
import json
import os
import signal
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import time

from PIL import Image, ImageChops, ImageStat
from private_ui import private_environment

ROOT = Path(__file__).resolve().parents[1]
CONTROLS = 'assets/shovey/controls/'
SETTINGS = 'assets/shovey/shop/settings.png'
RECORDS = 'love/arcade.shovey'
FRAME = 'Shovey test frame '


def arguments(*, windows=False):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--program' if windows else '--binary', type=Path, required=True)
    parser.add_argument('--probe', type=Path, required=True, help='Instrumented current Linux player')
    return parser


def until(predicate, message, timeout=30):
    limit = time.monotonic() + timeout
    while time.monotonic() < limit:
        result = predicate()
        if result:
            return result
        time.sleep(.05)
    raise AssertionError(message() if callable(message) else message)


def xdo(*args):
    return subprocess.check_output(['xdotool', *map(str, args)], stderr=subprocess.DEVNULL, text=True).strip()


def read(path):
    return path.read_bytes() if path.is_file() else b''


def pixels_differ(first, second, threshold=4):
    return max(ImageStat.Stat(ImageChops.difference(first, second)).mean) > threshold


def checkpoint(data):
    assert data[:2] in (b'C1', b'C2', b'C3', b'C4', b'C5', b'C6'), data[:20]
    header, count = (6, 1000) if data[:2] in (b'C5', b'C6') else (4, 175)
    state = data[header + count:]
    assert state[:2] in (b'P1', b'P2', b'P3') and set(data[header:header + count]) <= set(b'01')
    return int(data[2:header], 16), data[header:header + count], state[:32], data[-8:]


class Window:
    def __init__(self, binary, profile, output, windows=False, locale="en_US.UTF-8"):
        self.binary, self.profile, self.output, self.windows = binary, profile, output, windows
        self.environment = private_environment(profile, {'SDL_AUDIODRIVER': 'dummy'})
        self.environment.update(LANG=locale, LC_ALL=locale)
        self.records = profile / 'data' / RECORDS
        self.log = profile / 'player.out'
        self.frame = None
        self.offset = 0
        self.pending = ''
        if windows:
            prefix = profile / 'wine'
            self.environment.update(WINEPREFIX=str(prefix), WINEDEBUG='-all')
            subprocess.run(['wineboot', '--init'], env=self.environment, check=True, timeout=180)
            users = prefix / 'drive_c/users'
            # Wine makes one user of its own; a container may not name one.
            user, = (path for path in users.iterdir() if path.name != 'Public')
            appdata = user / 'AppData/Roaming'
            self.records = appdata / RECORDS
            self.entity = appdata / 'ziran/entity'
        else:
            self.entity = profile / 'data/ziran/entity'
        self.records.mkdir(parents=True, exist_ok=True)

    def stop_wine(self):
        if self.windows:
            subprocess.run(['wineserver', '-k'], env=self.environment, check=False, timeout=20)
            subprocess.run(['wineserver', '-w'], env=self.environment, check=True, timeout=20)

    @contextmanager
    def run(self, *, cwd=None, startup_timeout=120):
        self.frame, self.offset, self.pending = None, 0, ''
        command = ['wine'] if self.windows else ['stdbuf', '-oL']
        with self.log.open('w') as log:
            self.process = subprocess.Popen([*command, str(self.binary)], cwd=cwd or self.binary.parent,
                                            env=self.environment, stdout=log, stderr=subprocess.STDOUT)
            try:
                self.window = until(self.find_window, self.diagnostics, startup_timeout)
                self.resize(480, 820)
                yield
                self.alive()
            finally:
                if self.process.poll() is None:
                    self.process.terminate()
                    try:
                        self.process.wait(timeout=12)
                    except subprocess.TimeoutExpired:
                        self.process.kill()
                        self.process.wait(timeout=12)
                if self.windows:
                    self.stop_wine()

    def diagnostics(self):
        with self.log.open('rb') as log:
            log.seek(max(0, self.log.stat().st_size - 2400))
            return f'{self.binary.name} ({self.process.poll()}): {log.read().decode(errors="replace")}'

    def alive(self):
        assert self.process.poll() is None, self.diagnostics()

    def find_window(self):
        self.alive()
        try:
            matches = xdo('search', '--onlyvisible', '--name', '^Shovey$').split()
        except subprocess.CalledProcessError:
            return None
        if self.output is not None:
            matches = [window for window in matches if window != self.output.window]
        if len(matches) == 1:
            return matches[0]
        return None

    def resize(self, width, height):
        def sized():
            bounds = xdo('getwindowgeometry', '--shell', self.window)
            return f'WIDTH={width}\nHEIGHT={height}\n' in bounds + '\n'
        screen_width = int(xdo('getdisplaygeometry').split()[0])
        xdo('windowmove', self.window, max(0, screen_width - width) if self.output else 0, 0)
        if not sized():
            xdo('windowsize', self.window, width, height)
        until(sized, f'Native window did not adopt {width}×{height}')

    def screenshot(self, *, full=False):
        self.alive()
        xdo('windowraise', self.window)
        data = subprocess.check_output(['import', '-window', self.window, 'png:-'])
        image = Image.open(BytesIO(data)).convert('RGB')
        return image if full else image.resize((144, 144))

    def focus(self):
        xdo('windowraise', self.window, 'windowfocus', '--sync', self.window)
        if self.windows:
            # Wine translates the completed X focus change to Win32 activation.
            time.sleep(.15)

    def key(self, name):
        self.focus()
        xdo('key', name)

    def double_click(self, x, y):
        self.focus()
        xdo('mousemove', '--window', self.window, round(x), round(y),
            'click', '--repeat', 2, '--delay', 120, 1)

    def point(self, x, y, stop=None):
        self.focus()
        xdo('mousemove', '--window', self.window, round(x), round(y))
        time.sleep(.035)
        xdo('mousedown', 1)
        if stop:
            time.sleep(.05)
            xdo('mousemove', '--window', self.window, round(stop[0]), round(stop[1]))
        time.sleep(.055)
        xdo('mouseup', 1)

    def observe(self):
        self.alive()
        with self.log.open() as log:
            log.seek(self.offset)
            self.pending += log.read()
            self.offset = log.tell()
        lines = self.pending.split('\n')
        self.pending = lines.pop()
        for line in lines:
            if line.startswith(FRAME):
                self.frame = json.loads(line[len(FRAME):])
        return self.frame or {}


class Player:
    def __init__(self, binary, probe, directory, *, windows=False, locale="en_US.UTF-8"):
        self.probe = Window(probe.resolve(strict=True), directory / 'probe', None, locale=locale)
        self.game = Window(binary.resolve(strict=True), directory / 'product', self.probe, windows, locale)
        assert not self.game.binary.samefile(self.probe.binary), 'Use the unpacked player as --binary or --program'

    @contextmanager
    def run(self, *, cwd=None):
        with ExitStack() as children:
            children.enter_context(self.probe.run())
            children.enter_context(self.game.run(cwd=cwd))
            self.page('title', timeout=90)
            until(lambda: ImageStat.Stat(self.game.screenshot()).stddev[0] > 12,
                  'Unpacked player never drew its Classic cover')
            # The loading artwork also has contrast. Wait for the actual title
            # before sending the first click to both windows.
            self.presented()
            yield self

    def frame(self):
        self.game.alive()
        return self.probe.observe()

    def wait(self, condition, description, timeout=30):
        def test():
            frame = self.frame()
            return frame if frame and condition(frame) else None
        def observed():
            frame = self.frame()
            state = {key: frame.get(key) for key in ('page', 'level', 'moves', 'w', 'h', 'labels')}
            return f'{description}: {state}'
        return until(test, observed, timeout)

    def page(self, name, timeout=30):
        return self.wait(lambda frame: frame['page'] == name, f'Missing {name} page', timeout)

    def target(self, name, frame=None):
        return next((item for item in (frame or self.frame())['targets'] if item['id'] == name and item['visible']), None)

    def click(self, name):
        frame = self.wait(lambda frame: self.target(name, frame), f'Missing {name} control')
        box = self.target(name, frame)
        self.point(box['x'] + box['w'] / 2, box['y'] + box['h'] / 2)

    def point(self, x, y, stop=None):
        if self.game.windows:
            self.presented()
        self.probe.point(x, y, stop)
        self.game.point(x, y, stop)

    def key(self, key):
        if self.game.windows:
            self.presented()
        self.probe.key(key)
        self.game.key(key)

    def size(self, width, height):
        self.probe.resize(width, height)
        self.game.resize(width, height)
        return self.wait(lambda frame: (frame['w'], frame['h']) == (width, height), 'Probe did not resize')

    def presented(self):
        until(lambda: not pixels_differ(self.probe.screenshot(), self.game.screenshot(), 6),
              'Unpacked player did not present the observed page')

    def changed_picture(self, original, description, threshold=4):
        def different():
            picture = self.game.screenshot()
            return picture if pixels_differ(original, picture, threshold) else None
        return until(different, description)

    def record(self, name):
        return read(self.game.records / name)

    def saved(self, name, expected):
        def diagnostic():
            def sample(data):
                if name == 'local.campaign' and data:
                    saved = checkpoint(data)
                    mismatch = next((index for index, pair in enumerate(zip(data, expected)) if pair[0] != pair[1]), None)
                    return saved[0], saved[1].count(b'1'), saved[2:], len(data), mismatch
                return data[:120]
            return (f'{name}: unpacked {sample(self.record(name))!r}, '
                    f'probe {sample(read(self.probe.records / name))!r}, expected {sample(expected)!r}')
        return until(lambda: self.record(name) == expected and read(self.probe.records / name) == expected,
                     diagnostic)

    def saved_campaign(self, frame):
        def position(data):
            state = checkpoint(data)[2]
            return int(state[2:4], 16), int(state[4:6], 16), int(state[12:20], 16)

        expected = frame['level'], frame['cell'], frame['moves']

        def matches():
            product = self.record('local.campaign')
            probe = read(self.probe.records / 'local.campaign')
            return (product and probe and position(product) == position(probe) == expected and
                    checkpoint(product) == checkpoint(probe))

        def diagnostic():
            product, probe = self.record('local.campaign'), read(self.probe.records / 'local.campaign')
            return (f'Campaign checkpoint expected {expected}, saved product {position(product) if product else None}, '
                    f'probe {position(probe) if probe else None}')

        return until(matches, diagnostic)

    def seed(self, **records):
        for name, value in records.items():
            for window in (self.probe, self.game):
                path = window.records / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(value)

    def move(self, action=None):
        moves = self.frame()['moves']
        if action is not None:
            action()
        else:
            for key in ('Left', 'Up', 'Right', 'Down'):
                self.key(key)
                try:
                    until(lambda: self.frame()['moves'] > moves, 'Direction did not move', 1)
                    break
                except AssertionError:
                    pass
        frame = self.wait(lambda view: view['moves'] == moves + 1, 'Expected one saved move')
        self.saved_campaign(frame)
        return frame

    def select_classic(self, level=1):
        self.click('levels')
        self.page('levels')
        self.click(f'level-{level}')
        return self.wait(lambda frame: frame['page'] == 'play' and frame['level'] == level, f'Classic level {level}')

    def dismiss_guide(self):
        for _ in range(8):
            # The guide can replace a prompt while the product catches up.
            self.presented()
            frame = self.frame()
            if self.target('Not now', frame):
                self.click('Not now')
                self.saved('level-updates', b'off')
            elif self.target('Swipe and tap', frame):
                self.click('Swipe and tap')
            elif frame['topic'] >= 0:
                self.click('guide-continue')
            else:
                return
            time.sleep(.22)
        assert self.frame()['topic'] == -1, self.frame()

    def audio(self):
        self.click(SETTINGS)
        self.page('settings')
        self.click(CONTROLS + 'sound-on.png')
        self.saved('sound', b'muted')
        self.click(CONTROLS + 'sound-off.png')
        self.saved('sound', b'on')
        self.click('close-settings')
        self.page('play')

    def assert_guest(self):
        for root in (self.game.records, self.game.entity):
            assert not list(root.rglob('game-progress*')), 'Guest published campaign progress'


@contextmanager
def private_window_manager(profile):
    """Wine needs a window manager to keep its pointer coordinates after moves."""
    environment = private_environment(profile, {'NO_AT_BRIDGE': '1', 'GIO_USE_VFS': 'local'})
    with (profile / 'manager.out').open('wb') as log:
        manager = subprocess.Popen(['dbus-run-session', '--', 'xfwm4', '--compositor=off',
                                    '--sm-client-disable'], env=environment,
                                   stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            def ready():
                assert manager.poll() is None, 'Private window manager exited'
                output = subprocess.check_output(['xprop', '-root', '_NET_SUPPORTING_WM_CHECK'], text=True)
                return 'window id #' in output
            until(ready, 'Private window manager did not start')
            yield
        finally:
            if manager.poll() is None:
                os.killpg(manager.pid, signal.SIGTERM)
                try:
                    manager.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    os.killpg(manager.pid, signal.SIGKILL)
                    manager.wait(timeout=5)


@contextmanager
def session(args, *, windows=False, locale="en_US.UTF-8"):
    with TemporaryDirectory(prefix='shovey-native-ui-') as scratch, ExitStack() as resources:
        directory = Path(scratch)
        if windows:
            resources.enter_context(private_window_manager(directory / 'window-manager'))
        yield Player(args.program if windows else args.binary, args.probe, directory, windows=windows, locale=locale)
