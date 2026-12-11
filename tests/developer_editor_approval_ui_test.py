"""An approved level can publish while the editor remains usable."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from PIL import Image, ImageChops
from editor_ui_driver import EditorUiDriver, prepare_editor_profile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--binary', type=Path, default=ROOT / 'build/shovey-level-editor')
parser.add_argument('--output', type=Path, default=Path(tempfile.mkdtemp(prefix='shovey-editor-approval-')))
args = parser.parse_args()
assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
profile = Path(tempfile.mkdtemp(prefix='profile-', dir=output))
drafts = profile / 'backup/editor-drafts'
for folder in (drafts, profile / 'levels', profile / 'scripts', profile / 'backup/redesign', profile / 'backup/original'):
    folder.mkdir(parents=True, exist_ok=True)
for path in drafts.iterdir():
    shutil.rmtree(path) if path.is_dir() else path.unlink()
(drafts / 'orientation').write_text('portrait')
shutil.copytree(ROOT / 'assets', profile / 'assets')
pieces = [12] * 240
pieces[13], pieces[14] = 10, 7
tiles = [kind if kind == 12 else 77 if kind == 7 else 0 for kind in pieces]
def rows(layer):
    return [''.join(f'{kind:02x}' for kind in layer[at:at + 12]) for at in range(0, 240, 12)]
level = dict(number=1, cells=rows(pieces), solution='2')
(profile / 'backup/editor-publish.json').unlink(missing_ok=True)
(profile / 'backup/original/classic-levels.zi').write_text('number == 73 { return "' + ''.join(rows(pieces)) + '" }')
(profile / 'backup/redesign/stuck.txt').write_text(''.join(f'classic {n}\n' for n in range(3, 176)))
(profile / 'levels/classic.json').write_text(json.dumps(dict(
    edition='classic', width=12, height=20, levels=[level, dict(level, number=2)]), indent=1) + '\n')
campaign = dict(levels=[dict(level, number=n, tiles=rows(tiles), decorations=rows([0] * 240))
                       for n in range(1, 24)])
(profile / 'levels/approved.json').write_text(json.dumps(campaign))
(drafts / 'publish-status').write_text('Published')
(drafts / '001.published').write_text(''.join(rows(pieces) + rows(tiles)) + '00' * 240)
(drafts / '002.hex').write_text(''.join(rows(pieces) + rows(tiles)) + '00' * 240)
(profile / 'scripts/editor_actions.py').write_text('''from pathlib import Path
import sys, time, json
root = Path('backup/editor-drafts')
(root / 'worker-started').write_text(' '.join(sys.argv[1:]))
if sys.argv[1] in ('update', 'approve'):
    number = int(sys.argv[2])
    level = json.loads(Path('levels/approved.json').read_text())['levels'][number - 1]
    board = ''.join(level['cells'] + level['tiles'] + level['decorations'])
    request = root / f'{number:03}.approval-request'
    if request.exists(): board = request.read_text().splitlines()[0]
    job = dict(board=board, state='checking')
    (root / f'{number:03}.publication').write_text(json.dumps(job))
time.sleep(2)
if sys.argv[1] in ('update', 'approve'):
    job['state'] = 'published'
    (root / f'{number:03}.publication').write_text(json.dumps(job))
(root / 'worker-done').write_text('done')
if sys.argv[1] in ('glm', 'glm-redesign', 'glm-prettify', 'fix'):
    (root / (f'{int(sys.argv[2]):03}.glm-state')).write_text('error')
''')
prepare_editor_profile(ROOT, profile)
environment = {k: v for k, v in os.environ.items()
               if k not in ('WAYLAND_DISPLAY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER')}
environment.update(SDL_VIDEODRIVER='x11', SDL_AUDIODRIVER='dummy', HARMONY_DESKTOP_RECOVERY='0')
driver_folder = profile / 'driver'
driver_folder.mkdir()
environment['KRYON_TEST_DRIVER'] = str(driver_folder)
environment['SHOVEY_EDITOR_ROOT'] = str(profile)
with (output / 'app.log').open('w') as log:
    child = subprocess.Popen([str(args.binary.resolve()), '1'],
                             cwd=profile, env=environment, stdout=log, stderr=subprocess.STDOUT)
    try:
        for attempt in range(300):
            windows = subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)],
                                     capture_output=True, text=True).stdout.split()
            if windows:
                break
            assert child.poll() is None
            time.sleep(0.05)
        assert windows
        window = windows[0]
        driver = EditorUiDriver(driver_folder, child, window)
        def click(x, y):
            subprocess.run(['xdotool', 'mousemove', '--window', window, str(x), str(y), 'click', '1'], check=True)
        time.sleep(0.6)
        subprocess.run(['xdotool', 'windowfocus', window], check=True)
        driver.press('Classic 1')
        def map_colors():
            deadline, opening_levels = time.monotonic() + 15, False
            while time.monotonic() < deadline:
                tree = driver.nodes()
                nodes = {n.get('key'): n for n in tree if n.get('kind') == 'button'}
                if all(f'level-{n}' in nodes for n in range(1, 176)):
                    break
                if not opening_levels and any(n.get('key') == 'map-viewport' for n in tree):
                    driver.press('Levels')
                    opening_levels = True
                time.sleep(.025)
            else:
                raise AssertionError('Approval selector did not show all 175 levels: ' + repr(list(nodes)))
            subprocess.run(['xdotool', 'mousemove', '--window', window, '4', '4'], check=True)
            shot = output / 'approvals-map.png'
            subprocess.run(['import', '-window', window, str(shot)], check=True)
            with Image.open(shot).convert('RGB') as image:
                return [image.getpixel((int(nodes[f'level-{n}']['x'] + 12),
                                        int(nodes[f'level-{n}']['y'] + nodes[f'level-{n}']['height'] - 10)))
                        for n in range(1, 176)]
        def edit_first():
            node = next((n for n in driver.nodes() if n.get('key') == 'level-1'), None)
            if node: driver.press(key='level-1')
            else: driver.press('Edit')
        purple = (159, 111, 209)
        colors = map_colors()
        assert all(color == purple for color in colors[:23]), colors
        assert colors[23] != purple and colors[24] != purple
        campaign['levels'].append(dict(level, number=24, tiles=rows(tiles), decorations=rows([0] * 240)))
        (profile / 'levels/approved.json').write_text(json.dumps(campaign))
        (drafts / 'publish-status').write_text('Updating…')
        time.sleep(2.3)
        colors = map_colors()
        assert all(color == purple for color in colors[:24]) and colors[24] != purple, colors
        edit_first()
        driver.press('Approve', allow_disabled=True)  # Up-to-date levels have a disabled approval control.
        time.sleep(0.2)
        assert not (drafts / 'worker-started').exists()
        (drafts / '001.published').unlink()
        (drafts / 'publish-status').write_text('Update failed. Retry.')
        time.sleep(2.3)
        driver.press('Approve')  # A failed unpublished approval can still retry.
        for attempt in range(400):
            if (drafts / 'worker-started').exists():
                break
            time.sleep(0.025)
        assert (drafts / 'worker-started').read_text() == 'approve 1'
        assert not (drafts / 'worker-done').exists()
        driver.press('Next')  # Next is usable before publication completes.
        time.sleep(0.15)
        assert (drafts / 'place').read_text().strip() == '2'
        assert not (drafts / 'worker-done').exists()
        # Level 1's publication cannot disable Level 2's update.
        driver.press('Update' if any(n.get('label') == 'Update' for n in driver.nodes()) else 'Approve')
        for attempt in range(400):
            if (drafts / 'worker-started').read_text() == 'approve 2': break
            time.sleep(.025)
        assert (drafts / 'worker-started').read_text() == 'approve 2', 'Another level was globally blocked'
        subprocess.run(['import', '-window', window, str(output / 'editor.png')], check=True)
        for attempt in range(400):
            if (drafts / 'worker-done').exists():
                break
            time.sleep(0.025)
        assert (drafts / 'worker-done').exists()
        prior_request = (drafts / '001.approval-request').read_bytes()
        driver.press('Previous')  # Return to the approved board.
        time.sleep(0.15)
        driver.press('Mossy floor')  # Moss floor, before every wall brush.
        time.sleep(0.15)
        # Paint under Shovey in the full-height board, rather than the old
        # lower comparison panel. The cosmetic edit preserves its winning route.
        with Image.open(output / 'editor.png') as screenshot:
            width, height = screenshot.size
        cell = int(min((width - 388) / 12, (height - 136) / 20))
        x = int(8 + (width - 388 - cell * 12) / 2 + 1.5 * cell)
        y = int(130 + (height - 136 - cell * 20) / 2 + 1.5 * cell)
        click(x, y)
        for attempt in range(80):
            proof = drafts / '001.proof'
            if proof.exists() and proof.read_text().splitlines()[0][480 + 13 * 2:482 + 13 * 2] == '67':
                break
            time.sleep(0.05)
        # A prior approval without a published board cannot publish edits
        # automatically. The first publication needs the Approve click.
        assert (drafts / '001.approval-request').read_bytes() == prior_request
        driver.press('Update' if any(n.get('label') == 'Update' for n in driver.nodes()) else 'Approve')
        for attempt in range(120):
            if (drafts / '001.approval-request').read_bytes() != prior_request:
                break
            time.sleep(0.05)
        requested = (drafts / '001.approval-request').read_text().splitlines()[0]
        assert requested[480 + 13 * 2:482 + 13 * 2] == '67'
        assert (drafts / '001.approved').read_text() == requested
        for attempt in range(400):
            if (drafts / 'worker-started').read_text() == 'approve 1':
                break
            time.sleep(0.025)
        assert (drafts / 'worker-started').read_text() == 'approve 1'
        time.sleep(2.1)  # Let our detached disposable worker finish too.
        # Server-backed colors compare the open draft, not just its approval.
        (profile / 'backup/editor-publish.json').write_text('{}')
        base_board = ''.join(rows(pieces) + rows(tiles)) + '00' * 240
        server = dict(status='verified', boards=[requested] + [base_board] * 23)
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        driver.press('Classic 1')
        time.sleep(2.3)
        colors = map_colors()
        assert colors[0] == purple, colors[0]
        # Moving a pit between equivalent raw layers does not change its board.
        local_pit = base_board[:30] + '05' + base_board[32:]
        server_pit = base_board[:30] + '00' + base_board[32:510] + '05' + base_board[512:]
        (drafts / '002.hex').write_text(local_pit)
        server['boards'][1] = server_pit
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        assert map_colors()[1] == purple, 'Equivalent pit layers were marked changed'
        assert (drafts / '002.hex').read_text() == local_pit, 'Status comparison rewrote the draft'
        server['boards'][1] = server_pit[:510] + '06' + server_pit[512:]
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        assert map_colors()[1] == (218, 132, 167), 'A different pit colour was hidden'
        (drafts / '002.hex').write_text(base_board)
        server['boards'][1] = base_board
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        # Places nobody approved share one plain colour; no similarity score.
        assert colors[72] == colors[73] == (72, 80, 78), (colors[72], colors[73])
        server['boards'][0] = base_board
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        assert map_colors()[0] == (218, 132, 167), 'Changed local board must be pink'
        edit_first()
        # Compare like-sized boards: open Diff with the matching server board,
        # then change the server copy while the comparison remains open.
        server['boards'][0] = requested
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        driver.press('Differences')
        subprocess.run(['xdotool', 'mousemove', '--window', window, '4', '4'], check=True)
        # Diff resizes both boards; let their smooth image copies finish before
        # comparing pixels with the later server-update screenshot.
        time.sleep(1)
        subprocess.run(['import', '-window', window, str(output / 'diff-before.png')], check=True)
        server['boards'][0] = base_board
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        subprocess.run(['xdotool', 'mousemove', '--window', window, '4', '4'], check=True)
        subprocess.run(['import', '-window', window, str(output / 'diff.png')], check=True)
        with Image.open(output / 'diff-before.png').convert('RGB') as before, Image.open(output / 'diff.png').convert('RGB') as after:
            width, height = after.size
            area = next(n for n in driver.nodes() if n.get('key') == 'editor-board')
            cell = area['width'] / 12
            x, y = round(area['x']), round(area['y'])
            def crop(at):
                left, top = x + at % 12 * cell, y + at // 12 * cell
                return tuple(round(v) for v in (left, top, left + cell, top + cell))
            assert ImageChops.difference(before.crop(crop(13)), after.crop(crop(13))).getbbox(), 'Changed cell lacks its diff highlight'
            assert not ImageChops.difference(before.crop(crop(14)), after.crop(crop(14))).getbbox(), 'Diff highlighted an unchanged cell'
        (drafts / 'worker-started').unlink()
        (drafts / 'worker-done').unlink()
        driver.press('Update' if any(n.get('label') == 'Update' for n in driver.nodes()) else 'Approve')
        for attempt in range(400):
            if (drafts / 'worker-started').exists(): break
            time.sleep(.025)
        assert (drafts / 'worker-started').read_text() == 'approve 1', 'Pink level cannot update'
        time.sleep(2.1)
        driver.press('Classic 1')
        server['status'] = 'unavailable'
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        assert map_colors()[0] == (144, 148, 148), 'An unavailable server cannot claim a match'
        server.update(status='verified', boards=[requested] + [base_board] * 23)
        (drafts / 'server-campaign.json').write_text(json.dumps(server))
        time.sleep(2.3)
        assert map_colors()[0] == purple
        edit_first()
        (drafts / 'worker-started').unlink()
        driver.press('Update all')
        for attempt in range(400):
            if (drafts / 'worker-started').exists(): break
            time.sleep(.025)
        assert (drafts / 'worker-started').read_text() == 'update-all 1'
        (drafts / 'publish-status').write_text('Checking levels 1/2…')
        time.sleep(2.3)
        (drafts / 'worker-started').unlink()
        driver.press('Update all')
        time.sleep(.2)
        assert (drafts / 'worker-started').read_text() == 'update-all 1', 'Bulk update could not enter the queue'
        time.sleep(2.1)
        (drafts / 'worker-started').unlink()
        (drafts / 'publish-status').write_text('Published · 1 not updated')
        time.sleep(2.3)
        assert not any(n.get('label') == 'Fix it' for n in driver.nodes()), 'A verified win must not offer repair'
        assert not (drafts / 'worker-started').exists()
        # A completed unsuccessful check is remembered for this exact draft.
        # Its moved home needs a different route from the existing saved win.
        candidate = list(requested)
        for start, value in ((14 * 2, '00'), (15 * 2, '07'), (480 + 15 * 2, '00')):
            candidate[start:start + 2] = value
        candidate = ''.join(candidate)
        (drafts / '001.hex').write_text(candidate)
        fingerprint = subprocess.check_output(['sha256sum', str(profile / 'build/shovey-solve-classic')], text=True).split()[0]
        (drafts / '001.check').write_text(candidate + '\n3\n' + fingerprint)
        driver.press('Next')
        driver.press('Previous')
        time.sleep(.3)
        driver.press('Fix it')
        for attempt in range(400):
            if (drafts / 'worker-started').exists(): break
            time.sleep(.025)
        assert (drafts / 'worker-started').read_text() == 'fix 1'
        assert any('No route found' in n.get('label', '') for n in driver.nodes()), 'The remembered unsuccessful check was hidden by the GLM job'
        driver.press('Next')
        assert (drafts / 'place').read_text().strip() == '2', 'GLM repair blocked navigation'
        time.sleep(2.1)
        time.sleep(2.3)
        for index, action in enumerate(('glm', 'glm-redesign', 'glm-prettify')):
            (drafts / 'worker-started').unlink(missing_ok=True)
            base = (drafts / '002.hex').read_bytes() if (drafts / '002.hex').exists() else None
            driver.press('GLM')
            time.sleep(.25)
            subprocess.run(['import', '-window', window, str(output / f'glm-menu-{index}.png')], check=True)
            driver.press(('Modify', 'Redesign', 'Prettify')[index])
            for attempt in range(400):
                if (drafts / 'worker-started').exists(): break
                time.sleep(.025)
            assert (drafts / 'worker-started').read_text() == action + ' 2', f'Wrong GLM menu action {index}'
            if base is not None:
                assert (drafts / '002.hex').read_bytes() == base, 'Menu click painted the board below it'
            time.sleep(2.7)
        print('Approval retries and saves passed; server matches purple, changed drafts pink, unverified gray; unapproved places plain')
    finally:
        if windows:
            subprocess.run(['import', '-window', windows[0], str(output / 'last.png')], check=True)
        child.terminate()
        child.wait(timeout=10)
