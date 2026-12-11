"""Exercise the developer editor on an isolated display and disposable drafts."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time
import tempfile

from PIL import Image, ImageChops
from editor_ui_driver import EditorUiDriver, prepare_editor_profile

ROOT = Path(__file__).resolve().parents[1]

assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
output = Path(os.environ.get('SHOVEY_EDITOR_UI_OUTPUT', tempfile.mkdtemp(prefix='shovey-editor-ui-')))
output.mkdir(parents=True, exist_ok=True)
profile = output / 'profile'
(profile / 'backup/editor-drafts').mkdir(parents=True, exist_ok=True)
(profile / 'levels').mkdir(exist_ok=True)
shutil.copyfile(ROOT / 'levels/approved.json', profile / 'levels/classic.json')
if (profile / 'assets').is_symlink():
    (profile / 'assets').unlink()
for folder in ('shovey/sprites', 'shovey-landscape/sprites'):
    shutil.copytree(ROOT / 'assets' / folder, profile / 'assets' / folder, dirs_exist_ok=True)
level = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]
pieces = ''.join(level['cells'])
(profile / 'backup/editor-drafts/001.hex').write_text(pieces + '0c' + '4d' * 239 + '00' * 240)
(profile / 'backup/editor-drafts/place').write_text('1')
(profile / 'backup/editor-drafts/orientation').write_text('portrait')
prepare_editor_profile(ROOT, profile)
environment = {key: value for key, value in os.environ.items()
               if key not in ('WAYLAND_DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER')}
environment |= {'HARMONY_DESKTOP_RECOVERY': '0', 'SDL_VIDEODRIVER': 'x11', 'SDL_AUDIODRIVER': 'dummy'}
driver_folder = output / 'driver'
driver_folder.mkdir(exist_ok=True)
for name in ('command', 'reply'):
    (driver_folder / name).unlink(missing_ok=True)
environment['KRYON_TEST_DRIVER'] = str(driver_folder)
environment['SHOVEY_EDITOR_ROOT'] = str(profile)
with (output / 'app.log').open('w') as log:
    child = subprocess.Popen([str(ROOT / 'build/shovey-level-editor'), '1', '--no-auto-publish'],
                             cwd=profile, env=environment, stdout=log, stderr=subprocess.STDOUT)
    try:
        windows = []
        for attempt in range(300):
            result = subprocess.run(['xdotool', 'search', '--onlyvisible', '--name', '^Shovey level editor$'], text=True, capture_output=True)
            windows = result.stdout.split()
            if windows: break
            assert child.poll() is None, 'The editor exited before mapping its window'
            time.sleep(0.05)
        assert windows, 'The test editor did not map its own window'
        window = windows[0]
        driver = EditorUiDriver(driver_folder, child, window)
        subprocess.run(['xdotool', 'windowfocus', window], check=True)
        deadline = time.monotonic() + 30
        while not any(node.get('key') == 'editor-board' for node in driver.nodes()):
            assert time.monotonic() < deadline, 'Editor did not render its board'
            time.sleep(.05)
        for width, height in ((1500, 1000), (1437, 937)):
            subprocess.run(['xdotool', 'windowsize', window, str(width), str(height)], check=True)
            time.sleep(0.2)
            edit_height = height - 136
            cell = int(min((width - min(360, width * .27) - 28) / 12, edit_height / 20))
            origin_x = int(8 + (width - min(360, width * .27) - 28 - cell * 12) / 2)
            origin_y = int(130 + (edit_height - cell * 20) / 2)
            tiles = [dict(x=origin_x + at % 12 * cell, y=origin_y + at // 12 * cell,
                          width=cell, height=cell) for at in range(240)]
            shot = output / f'editor-{width}.png'
            subprocess.run(['import', '-window', window, str(shot)], check=True)
            with Image.open(shot).convert('RGB') as image:
                for at in range(239):
                    if at == 0 or at % 12 == 11 or pieces[at * 2:at * 2 + 4] != '0000':
                        continue
                    tile = tiles[at]
                    x = int(tile['x'] + tile['width'])
                    y = int(tile['y'] + tile['height'] / 2)
                    for dx in (-1, 0):
                        red, green, blue = image.getpixel((x + dx, y))
                        assert green > red and green > blue, ('grass seam', x + dx, y, (red, green, blue))
        def click(x, y, button=1):
            subprocess.run(['xdotool', 'mousemove', '--window', window, str(int(x)), str(int(y)),
                            'mousedown', str(button)], check=True)
            time.sleep(0.08)
            subprocess.run(['xdotool', 'mouseup', str(button)], check=True)
            time.sleep(0.15)

        def draft():
            return (profile / 'backup/editor-drafts/001.hex').read_text()

        at = next(at for at in range(13, 227) if pieces[at * 2:at * 2 + 2] == '00')
        x = origin_x + (at % 12 + 0.5) * cell
        y = origin_y + (at // 12 + 0.5) * cell
        palette = width - min(360, width * .27) - 8
        driver.press('Objects')  # Objects
        driver.press('Crate')  # Crate
        click(x, y)
        assert draft()[at * 2:at * 2 + 2] == '09'
        driver.press('Flowers')  # Flowers share the object layer
        click(x, y)
        saved = draft()
        assert saved[at * 2:at * 2 + 2] == '09'
        assert saved[480 + at * 2:482 + at * 2] == '4d'
        assert saved[960 + at * 2:962 + at * 2] == '39'
        click(x, y, 3)            # Objects clears both objects and flowers, preserving the tile
        cleared = draft()
        assert cleared[at * 2:at * 2 + 2] == '00'
        assert cleared[480 + at * 2:482 + at * 2] == '4d'
        assert cleared[960 + at * 2:962 + at * 2] == '00'
        subprocess.run(['xdotool', 'windowfocus', window, 'key', '--window', window, 'z'], check=True)
        time.sleep(0.15)
        assert draft() == saved, 'Undo must restore all three layers'
        driver.press('Objects')  # Object erasing preserves a wall tile
        click(origin_x + 0.5 * cell, origin_y + 0.5 * cell, 3)
        assert draft()[480:482] == '0c', 'Objects erased the wall tile'
        click(x, y, 3)
        cleared = draft()
        assert cleared[at * 2:at * 2 + 2] == '00'
        assert cleared[480 + at * 2:482 + at * 2] == '4d'
        assert cleared[960 + at * 2:962 + at * 2] == '00'
        # Abyss clears every overlaid object and decoration in one stroke.
        driver.press('Flowers')
        click(x, y)
        driver.press('Tiles')
        driver.press('Abyss')
        click(x, y)
        cleared = draft()
        assert cleared[at * 2:at * 2 + 2] == '00'
        assert cleared[480 + at * 2:482 + at * 2] == '41'
        assert cleared[960 + at * 2:962 + at * 2] == '00'
        driver.press('Objects')
        # Objects has more icons than fit vertically
        subprocess.run(['xdotool', 'mousemove', '--window', window, str(palette + 50), '500'], check=True)
        time.sleep(0.15)
        before = output / 'scroll-before.png'
        after = output / 'scroll-after.png'
        subprocess.run(['import', '-window', window, str(before)], check=True)
        subprocess.run(['xdotool', 'click', '--repeat', '8', '--delay', '20', '5'], check=True)
        time.sleep(0.5)
        subprocess.run(['import', '-window', window, str(after)], check=True)
        with Image.open(before).convert('RGB') as first, Image.open(after).convert('RGB') as second:
            assert ImageChops.difference(first.crop((palette, 152, width, height)),
                                        second.crop((palette, 152, width, height))).getbbox(), 'Palette wheel did not scroll'
            assert not ImageChops.difference(first.crop((palette, 112, width, 148)),
                                            second.crop((palette, 112, width, 148))).getbbox(), 'Tabs scrolled with the palette'
        # The private developer editor must retain its official-level selector.
        driver.press('Classic 1')
        selector = driver.nodes()
        (output / 'selector-first.json').write_text(json.dumps(selector, indent=2))
        assert any(node.get('key') == "map-viewport" and node.get('visible') for node in selector), 'Developer selector missing'
        assert any(node.get('label') == 'Levels' and node.get('visible') for node in selector), 'Developer level list missing'
        driver.press('Levels')
        for number in (94, 97, 98, 99):
            (output / f'selector-{number}.json').write_text(json.dumps(driver.nodes(), indent=2))
            driver.press(str(number))
            deadline = time.monotonic() + 5
            while (profile / 'backup/editor-drafts/place').read_text().strip() != str(number) and time.monotonic() < deadline:
                time.sleep(.025)
            assert (profile / 'backup/editor-drafts/place').read_text().strip() == str(number), 'Developer selector opened the wrong board'
            title = f'Classic {number}'
            assert any(node.get('label') == title and node.get('visible') for node in driver.nodes()), title
            driver.press(title)
            driver.press('Levels')
        subprocess.run(['xdotool', 'key', '--window', window, 'Escape'], check=True)
        time.sleep(.15)
        assert any(node.get('label') == 'Classic 99' and node.get('visible') for node in driver.nodes())
        print('Developer editor: selector opens 94/97/98/99; seamless tiles, layers, layer-scoped right-click, undo, wheel scrolling and fixed tabs passed')
    finally:
        child.terminate()
        child.wait(timeout=10)
