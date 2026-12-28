"""Exercise the current reminder calendar and optionally verify built Android APKs."""

import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ANDROID = '{http://schemas.android.com/apk/res/android}'
ALARM = 'com.ziran.modules.AlarmReceiver'
BOOT = 'com.ziran.modules.BootReceiver'
PERMISSIONS = {'android.permission.POST_NOTIFICATIONS', 'android.permission.RECEIVE_BOOT_COMPLETED'}
ACTIONS = {'android.intent.action.BOOT_COMPLETED', 'android.intent.action.TIME_SET',
           'android.intent.action.TIMEZONE_CHANGED', 'android.intent.action.MY_PACKAGE_REPLACED'}


def check_receivers(manifest):
    application = manifest.find('application')
    for name, actions in ((ALARM, set()), (BOOT, ACTIONS)):
        items = [item for item in application.findall('receiver') if item.get(ANDROID + 'name') == name]
        assert len(items) == 1, name
        assert items[0].get(ANDROID + 'exported') == ('true' if name == BOOT else 'false')
        assert actions == {item.get(ANDROID + 'name') for item in items[0].findall('intent-filter/action')}


def check_manifest(manifest):
    application = manifest.find('application')
    assert application.get(ANDROID + 'allowBackup') == 'true'
    assert application.get(ANDROID + 'fullBackupContent') == '@xml/backup_rules'
    assert application.get(ANDROID + 'dataExtractionRules') == '@xml/data_extraction_rules'
    aliases = {item.get(ANDROID + 'name'): item.get(ANDROID + 'targetActivity')
               for item in application.findall('activity-alias')}
    assert aliases['xyz.waozi.arcade.ArcadeActivity'] == 'com.ziran.app.LoveActivity'


def check_apk(apk, apkanalyzer, aapt2):
    xml = subprocess.check_output([str(apkanalyzer), 'manifest', 'print', str(apk)], text=True)
    manifest = ET.fromstring(xml)
    # apkanalyzer can print compiled references instead of XML resource names.
    resources = subprocess.check_output([str(aapt2), 'dump', 'resources', str(apk)], text=True)
    names = dict(re.findall(r'resource (0x[0-9a-f]+) (xml/\w+)', resources))
    application = manifest.find('application')
    for key in ('fullBackupContent', 'dataExtractionRules'):
        value = application.get(ANDROID + key, '')
        if value.startswith('@ref/'):
            application.set(ANDROID + key, '@' + names[value[5:]])
    check_manifest(manifest)
    check_receivers(manifest)
    assert PERMISSIONS <= {item.get(ANDROID + 'name') for item in manifest.findall('uses-permission')}
    with subprocess.Popen([str(apkanalyzer), 'dex', 'packages', '--defined-only', str(apk)],
                          stdout=subprocess.PIPE, text=True) as process:
        needed = {ALARM, BOOT, 'com.ziran.modules.DailyAlarms'}
        for line in process.stdout:
            fields = line.split()
            if fields:
                needed.discard(fields[-1])
        assert process.wait() == 0
        assert not needed, f'{apk}: missing defined classes {needed}'
    with zipfile.ZipFile(apk) as archive:
        binaries = {'lib/arm64-v8a/libziran.so', 'lib/armeabi-v7a/libziran.so'}
        assert binaries <= set(archive.namelist()), f'{apk}: missing production ABI'
    print(f'{apk}: merged permissions, receivers, calendar and both production ABIs passed')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sdk = Path(os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME') or Path.home() / 'Android/Sdk')
    parser.add_argument('--host', type=Path, default=ROOT.parents[1] / 'ziran/ziran/modules/host')
    parser.add_argument('--android-jar', type=Path, default=sdk / 'platforms/android-35/android.jar')
    parser.add_argument('--apkanalyzer', type=Path, default=sdk / 'cmdline-tools/latest/bin/apkanalyzer')
    parser.add_argument('--aapt2', type=Path, default=sdk / 'build-tools/36.0.0/aapt2')
    parser.add_argument('--apk', type=Path, action='append', default=[])
    args = parser.parse_args()
    check_manifest(ET.parse(ROOT / 'packaging/android/LoveManifest.xml').getroot())
    alarms = args.host / 'alarms'
    service = json.loads((alarms / 'service.json').read_text())['android']
    assert PERMISSIONS <= set(service['permissions'])
    # The host service supplies both receivers when Ziran merges the APK manifest.
    receivers = {item['name']: item for item in service['receivers']}
    assert receivers[ALARM]['exported'] is False and not receivers[ALARM].get('actions')
    assert receivers[BOOT]['exported'] is True and set(receivers[BOOT]['actions']) == ACTIONS
    with tempfile.TemporaryDirectory(prefix='shovey-reminder-calendar-') as classes:
        subprocess.run(['javac', '-classpath', str(args.android_jar), '-d', classes,
                        *(str(alarms / name) for name in service['java']),
                        str(ROOT / 'tests/ChestReminderCalendar.java')], check=True)
        classpath = os.pathsep.join((classes, str(args.android_jar)))
        subprocess.run(['java', '-classpath', classpath, 'com.ziran.modules.ChestReminderCalendar'], check=True)
    for apk in args.apk:
        check_apk(apk.resolve(), args.apkanalyzer, args.aapt2)


if __name__ == '__main__':
    main()
