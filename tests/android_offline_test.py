"""Exercise offline saves on a fresh, disposable Android probe without screenshots."""
import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

import player_android_ui_test as ui


def exercise(device):
    cover = device.launch()
    print('Reached offline cover', flush=True)
    device.tap('Level 1' if device.target(cover, 'Level 1') else 'Play')
    frame = device.ready_board(1)
    device.move('D-pad', lambda direction: device.key('DPAD_' + ui.DIRECTIONS[direction]))
    ui.check_touch_and_resume(device, frame)
    print('D-pad, swipe, movement pad, Back, saved resume and restart passed', flush=True)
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


def exercise_campaign(device):
    device.adb('shell', 'am', 'start', '-W', '-n', device.package + '/com.ziran.app.LoveActivity')
    count = len(json.loads((ui.ROOT / 'levels/approved.json').read_text())['levels'])
    expected = [str(i) for i in range(1, count + 1)]
    expected.insert(28, '29a')
    previous = ''
    deadline = time.monotonic() + 120
    while time.monotonic() < deadline:
        if device.path is None:
            path = device.remote('find files -name campaign-report.txt 2>/dev/null || true').strip()
            if path:
                device.path = Path(path).parent
        report = device.record('campaign-report.txt') if device.path else ''
        if report and report != previous:
            lines = report.splitlines()
            print(lines[-1], flush=True)
            assert not lines[-1].startswith('Failed '), lines[-1]
            if lines[-1] == 'Completed campaign and returned to title':
                assert [line.split()[2] for line in lines if line.startswith('Completed level ')] == expected
                marks = ui.checkpoint(device.record('local.campaign').encode())[1]
                assert marks[:count] == b'1' * count, 'Missing saved completion'
                print(f'Confirmed all {count} saved wins, hidden 29a and finale', flush=True)
                return
            previous = report
            deadline = time.monotonic() + 120
        time.sleep(4)
    raise AssertionError('No campaign progress for two minutes')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--physical-serial', help='Expected device serial when --serial is a wireless endpoint')
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--build', action='store_true', help='Build the offline Android probe before testing')
    parser.add_argument('--catalog', action='store_true', help='Tour all boards in the disposable save')
    parser.add_argument('--campaign', action='store_true', help='Play all solutions in the campaign probe')
    args = parser.parse_args()
    if args.campaign and args.catalog:
        parser.error('--campaign uses its own APK and runs alone')
    package = 'xyz.waozi.shovey.campaign_test' if args.campaign else 'xyz.waozi.shovey.sync_test'
    entry = 'campaign_playthrough.lua' if args.campaign else ui.PROBE
    if args.build:
        sys.path.insert(0, str(ui.ROOT / 'scripts'))
        import player
        player.ENTRY = ui.ROOT / 'tests' / entry
        player.android(argparse.Namespace(release=False, fdroid=False, gplay=False, bundle=False,
                                          offline=True, application_id=package,
                                          output=args.apk, abis='arm64-v8a,armeabi-v7a'))
    ui.verify_apk(args.apk, package, entry)
    sdk = Path(os.environ.get('ANDROID_HOME', Path.home() / 'Android/Sdk'))
    permissions = subprocess.check_output([sdk / 'build-tools/36.0.0/aapt', 'dump', 'permissions', args.apk], text=True)
    assert 'android.permission.INTERNET' not in permissions
    device = ui.Android(args.serial, package)
    expected = args.physical_serial or args.serial
    if device.adb('shell', 'getprop', 'ro.serialno').strip() != expected:
        raise RuntimeError('Unexpected Android test device')
    if device.adb('shell', 'pm', 'list', 'packages', '-u', package).strip():
        raise RuntimeError('Disposable package or retained data already present')
    installed = device.adb('install', str(args.apk.resolve()))
    assert 'Success' in installed, installed
    try:
        model = device.adb('shell', 'getprop', 'ro.product.model').strip()
        info = device.adb('shell', 'dumpsys', 'package', package)
        abi = next(line.strip() for line in info.splitlines() if 'primaryCpuAbi=' in line)
        print(model, abi, flush=True)
        # Exercise offline play with reminders denied, without interacting with system dialogs.
        if int(device.adb('shell', 'getprop', 'ro.build.version.sdk')) >= 33:
            permission = 'android.permission.POST_NOTIFICATIONS'
            device.adb('shell', 'pm', 'revoke', package, permission)
            device.adb('shell', 'pm', 'set-permission-flags', package, permission, 'user-fixed')
        device.adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP')
        device.adb('shell', 'wm', 'dismiss-keyguard')
        if args.campaign:
            exercise_campaign(device)
            return
        exercise(device)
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
        removed = device.adb('uninstall', package)
        assert 'Success' in removed, removed
        assert not device.adb('shell', 'pm', 'path', package, check=False).strip()
        print('Removed disposable test package', flush=True)


if __name__ == '__main__':
    main()
