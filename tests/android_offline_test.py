"""Exercise offline saves on a fresh, disposable Android probe without screenshots."""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

import player_android_ui_test as ui


def exercise(device):
    cover = device.launch()
    print('Reached offline cover', flush=True)
    device.tap('Level 1' if device.target(cover, 'Level 1') else 'Play')
    frame = device.ready_board(1)
    route = json.loads((ui.ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
    for step, action in enumerate(route, 1):
        direction = (int(action) + (3 if frame['grid']['wide'] else 0)) % 4
        device.key('DPAD_' + ui.DIRECTIONS[direction])
        frame = device.wait(lambda f: not f['sliding'] and f['moves'] == step,
                            f'Missing move {step}', 10)
        device.save(frame)
        if step % 10 == 0 or step == len(route):
            print(f"Saved move {step} at cell {frame['cell']}", flush=True)
    device.wait(lambda f: 'Level 1 complete' in f['labels'], 'Missing win')
    device.tap('Next')
    device.ready_board(2)
    device.stop()
    device.launch()
    device.tap('levels')
    frame = device.level_list()
    tile = device.target(frame, 'level-1')
    assert sum(s['earned'] and tile['rawX'] < s['x'] < tile['rawX'] + tile['rawW'] and
               tile['rawY'] < s['y'] < tile['rawY'] + tile['rawH'] for s in frame['stars']) == 3
    # The first temporary profile may have adopted a guest win. Check both
    # records separately when the guest copy still exists.
    paths = device.remote('find files -name "local.result.*.1"').splitlines()
    records = [json.loads(device.record(Path(path).name)) for path in paths]
    assert records and all(r['moves'] == len(route) and r['level'] == 1 and
                           r['pack'] == 'shovey.classic' for r in records)
    assert len({r['board'] for r in records}) == 1
    assert len({r['owner'] for r in records if r['owner']}) <= 1
    print(f'After restart, level 1 has three stars and {len(route)} moves', flush=True)
    device.key('BACK')
    device.page('title')


def exercise_editor(device):
    ui.open_editor(device)
    device.tap('Classic')
    device.page('editor_edit')
    print('Created Classic draft', flush=True)
    device.tap('Name this level')
    device.require_focus()
    device.adb('shell', 'input', 'text', 'River')
    device.key('ENTER')
    device.wait(lambda f: 'River' in f['labels'], 'Draft rename failed')
    print('Renamed draft', flush=True)
    device.tap(ui.CONTROLS + 'levels.png')
    device.page('editor_levels')
    device.stop()
    device.launch()
    ui.open_editor(device)
    device.tap('Levels')
    frame = device.wait(lambda f: f['page'] == 'editor_levels' and 'River' in f['labels'],
                        'Renamed draft missing after restart')
    row = next(t for t in frame['text'] if t['label'] == 'River')
    device.input('tap', row['x'] + row['w'] / 2, row['y'] + row['h'] / 2)
    device.page('editor_edit')
    device.tap('Delete')
    device.tap('Delete now')
    device.page('editor_levels')
    device.stop()
    device.launch()
    ui.open_editor(device)
    device.tap('Levels')
    frame = device.wait(lambda f: f['page'] == 'editor_levels' and 'New level' in f['labels'],
                        'Editor catalog missing')
    assert 'River' not in frame['labels']
    print('Created, renamed, reopened and deleted a draft offline across restarts', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--physical-serial', help='Expected device serial when --serial is a wireless endpoint')
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--build', action='store_true', help='Build the offline Android probe before testing')
    parser.add_argument('--catalog', action='store_true', help='Tour all boards in the disposable save')
    parser.add_argument('--editor-only', action='store_true')
    args = parser.parse_args()
    ui.PACKAGE = 'xyz.waozi.shovey.sync_test'
    if args.build:
        sys.path.insert(0, str(ui.ROOT / 'scripts'))
        import player
        player.ENTRY = ui.ROOT / 'tests' / ui.PROBE
        player.android(argparse.Namespace(release=False, fdroid=False, gplay=False, bundle=False,
                                          offline=True, application_id=ui.PACKAGE,
                                          output=args.apk, abis='arm64-v8a,armeabi-v7a'))
    ui.verify_apk(args.apk)
    sdk = Path(os.environ.get('ANDROID_HOME', Path.home() / 'Android/Sdk'))
    permissions = subprocess.check_output([sdk / 'build-tools/36.0.0/aapt', 'dump', 'permissions', args.apk], text=True)
    assert 'android.permission.INTERNET' not in permissions
    device = ui.Android(args.serial)
    expected = args.physical_serial or args.serial
    if device.adb('shell', 'getprop', 'ro.serialno').strip() != expected:
        raise RuntimeError('Unexpected Android test device')
    if device.adb('shell', 'pm', 'list', 'packages', '-u', ui.PACKAGE).strip():
        raise RuntimeError('Disposable package or retained data already present')
    installed = device.adb('install', str(args.apk.resolve()))
    assert 'Success' in installed, installed
    try:
        model = device.adb('shell', 'getprop', 'ro.product.model').strip()
        info = device.adb('shell', 'dumpsys', 'package', ui.PACKAGE)
        abi = next(line.strip() for line in info.splitlines() if 'primaryCpuAbi=' in line)
        print(model, abi, flush=True)
        # Exercise offline play with reminders denied, without interacting with system dialogs.
        if int(device.adb('shell', 'getprop', 'ro.build.version.sdk')) >= 33:
            permission = 'android.permission.POST_NOTIFICATIONS'
            device.adb('shell', 'pm', 'revoke', ui.PACKAGE, permission)
            device.adb('shell', 'pm', 'set-permission-flags', ui.PACKAGE, permission, 'user-fixed')
        device.adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP')
        device.adb('shell', 'wm', 'dismiss-keyguard')
        if args.editor_only:
            device.launch()
        else:
            exercise(device)
        exercise_editor(device)
        if args.catalog:
            device.stop()
            device.launch()
            device.tap('levels')
            count = len(json.loads((ui.ROOT / 'levels/approved.json').read_text())['levels'])
            assert device.level_list()['count'] == count
            device.key('T')
            device.wait(lambda f: f['checkedLevels'] == count and f['page'] == 'levels', 'Catalog failed', 180)
            device.stop()
            device.launch()
            device.tap('levels')
            device.tap(f'level-{count}')
            device.save(device.ready_board(count))
            print(f'Opened and restored {count} boards, reopened Level {count} after restart', flush=True)
    finally:
        removed = device.adb('uninstall', ui.PACKAGE)
        assert 'Success' in removed, removed
        assert not device.adb('shell', 'pm', 'path', ui.PACKAGE, check=False).strip()
        print('Removed disposable test package', flush=True)


if __name__ == '__main__':
    main()
