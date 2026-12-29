"""Run under the Moto lock with an offline ARMv7 build of android-steps.lua."""
import argparse
import os
import statistics
import subprocess
import sys
import time
from pathlib import Path

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / 'tests'))
import player_android_ui_test as ui

if not __debug__:
    raise SystemExit('Device checks require Python assertions')
package = 'xyz.waozi.shovey.steps_test'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('apk', type=Path)
parser.add_argument('--build-only', action='store_true')
parser.add_argument('--csv', type=Path)
args = parser.parse_args()
apk = args.apk.resolve()
if args.build_only:
    sys.path.insert(0, str(root / 'scripts'))
    import player
    player.ENTRY = Path(__file__).resolve().with_suffix('.lua')
    player.android(argparse.Namespace(release=False, fdroid=False, gplay=False, bundle=False,
                                      offline=True, application_id=package, output=str(apk), abis='armeabi-v7a'))
    raise SystemExit(0)
ui.verify_apk(apk, package, 'android-steps.lua')
aapt = Path(os.environ.get('ANDROID_HOME', Path.home() / 'Android/Sdk')) / 'build-tools/36.0.0/aapt'
assert 'android.permission.INTERNET' not in subprocess.check_output([aapt, 'dump', 'permissions', apk], text=True)
device = ui.Android('ZE2223BQZT', package)
assert device.adb('shell', 'getprop', 'ro.serialno').strip() == 'ZE2223BQZT'
assert not device.adb('shell', 'pm', 'list', 'packages', '-u', package).strip()
if 'Success' not in device.adb('install', str(apk)):
    raise RuntimeError('Could not install disposable probe')
try:
    device.adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP')
    device.adb('shell', 'wm', 'dismiss-keyguard')
    device.adb('shell', 'am', 'start', '-W', '-n', package + '/com.ziran.app.LoveActivity')
    for _ in range(60):
        data = device.remote('find files -name steps.csv -exec cat {} \\; 2>/dev/null || true')
        if len(data.splitlines()) == 51:
            break
        time.sleep(1)
    rows = [list(map(float, line.split(','))) for line in data.splitlines()]
    assert [r[0] for r in rows] == list(range(1, 52))
    output = args.csv or apk.with_suffix('.csv')
    output.write_text('step,input_ms,update_ms,save_ms,draw_ms,interval_ms\n' + data + '\n')
    for index, label in enumerate(('input', 'update', 'save', 'draw', 'interval'), 1):
        values = sorted(row[index] for row in rows[1:50])
        print(label, 'median / p95 / max ms', statistics.median(values), values[46], values[-1])
    print('Winning step', rows[-1])
    print(device.remote(r'find files -name victory.txt -exec cat {} \;'))
    frames = device.remote(r'find files -name result.csv -exec cat {} \;')
    results = [line.split(',', 5) for line in frames.splitlines()]
    assert [int(r[0]) for r in results] == list(range(1, 101))
    output.with_suffix('.result.csv').write_text('frame,elapsed_ms,update_ms,draw_ms,interval_ms,stages\n' + frames + '\n')
    for row in sorted(results, key=lambda r: float(r[2]) + float(r[3]), reverse=True)[:5]:
        print('Result frame', *row)
finally:
    if 'Success' not in device.adb('uninstall', package):
        raise RuntimeError('Failed to remove steps probe')
    assert not device.adb('shell', 'pm', 'path', package, check=False).strip()
    print('Steps package removed')
