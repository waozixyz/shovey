"""Revisit the actual hidden chest in a disposable save on a private display."""
import argparse
import contextlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from PIL import Image, ImageChops, ImageStat

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--binary', type=Path, required=True)
parser.add_argument('--fixture', type=Path, required=True)
parser.add_argument('--driver-source', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args()
assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
assert os.environ.get('YUE_DESKTOP_RECOVERY') == '0'
sys.path.insert(0, str(args.driver_source / 'tests'))
from ui_driver import UiDriver
sys.path.insert(0, str(Path(__file__).resolve().parent))
from world_map_test_support import board_layout, enter_classic_map, wait_board_change

output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
driver = UiDriver(output / 'driver')
keys = ('left', 'up', 'right', 'down')
route = '0300000011022333311221211122'


@contextlib.contextmanager
def application(profile, name):
    log_path = output / (name + '.log')
    with log_path.open('w') as log:
        child = subprocess.Popen([str(args.binary.resolve())], cwd=args.binary.resolve().parent,
                                 env=os.environ | driver.environment() | {
                                     'ARCADE_DATA': str(profile), 'ENTITY_DATA': str(profile / 'entity'),
                                     'LANG': 'en_US.UTF-8', 'SDL_AUDIODRIVER': 'dummy'},
                                 stdout=log, stderr=subprocess.STDOUT)
        driver.attach(child, log_path)
        try:
            driver.wait(key=49224, role='button', timeout=60)
            driver.press(key=49224, role='button')
            # The level selector opens; Continue resumes the saved board.
            enter_classic_map(driver)
            driver.press(key=20104, role='button')
            driver.wait(label='Back', role='button')
            driver.wait_gone(key=49401)
            # Level 29's hidden room replaces the board; the game screen no longer names it.
            before = board_layout(driver)
            driver.key('left')
            wait_board_change(driver, before)
            time.sleep(.7)
            for direction in route:
                driver.key(keys[int(direction)])
                time.sleep(.12)
                if driver.find(label='You found a secret chest!') or driver.find(label='Empty chest'):
                    break
            driver.wait(key=20120, timeout=10)
            yield child
        finally:
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=10)


def close():
    # The dialog has both a close icon and a Close action. Select the action.
    nodes = driver.find(label='Close', role='button')
    assert nodes
    driver.press(key=nodes[-1]['key'])
    driver.wait_gone(key=20120)


def reopen():
    driver.press(key=20126)
    driver.wait(key=20120)


def capture(child, name):
    windows = subprocess.check_output(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)], text=True).split()
    assert len(windows) == 1
    subprocess.run(['import', '-window', windows[0], str(output / (name + '.png'))], check=True)
    (output / (name + '.json')).write_text(json.dumps(driver.tree(), indent=2) + '\n')


def check_chest_art(child, name, unclaimed):
    chest = driver.find(key=20126)[0]
    # Step back along the route so Shovey does not cover the chest's inside.
    driver.key('left')
    time.sleep(.4)
    capture(child, name)
    left, top = int(chest['x']), int(chest['y'])
    with Image.open(output / (name + '.png')) as picture:
        cell = picture.convert('RGB').crop((left, top, left + int(chest['width']), top + int(chest['height'])))
    # Compare the rendered chest with the current artwork. The modern Dew
    # reward is golden, so the old blue-pixel check rejected a correct chest.
    # Ignore transparent edges where the board shows through, and allow for
    # the renderer's scaling. Include the closed sprite to catch a missed open.
    errors = {}
    sprites = Path(__file__).resolve().parents[1] / 'assets/shovey/sprites'
    for state in ('open', 'empty', 'closed'):
        with Image.open(sprites / f'chest-{state}.png') as source:
            reference = source.convert('RGBA').resize(cell.size, Image.Resampling.BILINEAR)
        opaque = reference.getchannel('A').point(lambda alpha: 255 if alpha >= 250 else 0)
        # Four translucent gold rings pulse over an unclaimed chest. Match
        # that bounded tint as well as the sprite, so restart timing cannot
        # change which artwork passes. Claimed chests have no glow.
        colors = reference.convert('RGB')
        tints = (0.19, 0.24, 0.29, 0.34) if unclaimed else (0.0,)
        errors[state] = min(
            sum(ImageStat.Stat(ImageChops.difference(
                cell, Image.blend(colors, Image.new('RGB', cell.size, (255, 218, 126)), tint)),
                opaque).mean) / 3 for tint in tints)
    expected = 'open' if unclaimed else 'empty'
    assert errors[expected] < 30 and all(errors[expected] + 5 < error
                                       for state, error in errors.items() if state != expected), (
        f'{name}: expected {expected} chest artwork, pixel errors={errors}')
    driver.key('right')
    driver.wait(key=20120)


with tempfile.TemporaryDirectory(prefix='chest-', dir=output) as temporary:
    for state, expected in (('10', 'You found a secret chest!'), ('20', 'You have already claimed this chest’s Dew.')):
        profile = Path(temporary) / state
        records = profile / 'games/arcade.shovey/records'
        records.mkdir(parents=True)
        (records / 'local.campaign').write_text(args.fixture.read_text())
        (records / 'rewards').write_text('r1:' + state)
        controls = profile / 'games/arcade.shovey-player/records'
        controls.mkdir(parents=True)
        for folder in (records, controls):
            (folder / 'controls').write_text('off')
            (folder / 'level-updates').write_text('off')
        for attempt in range(2):
            with application(profile, state + '-' + str(attempt)) as child:
                driver.wait(label=expected)
                if state == '10':
                    driver.wait(label='Connect account', role='button')
                # A dialog takes movement; dismissing it leaves the player at
                # the chest, where tapping it must open the same dialog again.
                driver.key('left')
                close()
                check_chest_art(child, state + '-' + str(attempt) + '-board', state == '10')
                close()
                reopen()
                driver.wait(label=expected)
                close()
                reopen()
                driver.wait(label=expected)
                capture(child, state + '-' + str(attempt))
                assert (records / 'rewards').read_text() == 'r1:' + state
print('Chest UI local test: current reward artwork for unclaimed Dew, claimed chest empty; both stay open after restart and dialogs reopen')
