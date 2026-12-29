"""Check Shovey's platform boundaries on the current Ziran build path."""
import argparse
import json
import mmap
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as XML

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import player

ANDROID = '{http://schemas.android.com/apk/res/android}'
PUBLIC = ('levels/approved.boards', 'assets/shovey/sprites/atlas.frames',
          'assets/player/shovey-portrait.jpg')
PRIVATE = ('assets/paid/shovey-island.zx', 'assets/shovey-island', 'entity.zx')
SECRET_LEVELS = 'levels/secret.json'
PAGES_LIMIT = 25 * 1024 * 1024


class PlayerArtifactsTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory(prefix='shovey-artifacts-')
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        output = patch.object(player, 'OUT', self.root / 'build')
        output.start()
        self.addCleanup(output.stop)

    def assert_player_files(self, staged, *, private=False):
        for name in PUBLIC:
            self.assertEqual(player.digest(staged / name), player.digest(ROOT / name))
        for name in PRIVATE:
            self.assertFalse((staged / name).exists(), name)
        self.assertFalse(any((staged / 'assets/player').glob('shovey-editor-*')))
        original = ROOT / SECRET_LEVELS
        if private and original.is_file():
            self.assertEqual(player.digest(staged / SECRET_LEVELS), player.digest(original))
        else:
            self.assertFalse((staged / SECRET_LEVELS).exists())

    def test_web_uses_current_entry_assets_and_hashed_delivery_receipt(self):
        target = self.root / 'web-output'
        compiler = self.root / 'current ziran'
        (player.OUT / 'web-assets').mkdir(parents=True)
        (player.OUT / 'web-assets/stale.data').touch()

        def build(command, *, env):
            self.assertEqual(command[:-1], [compiler, 'build', ROOT / 'main.lua', '--sdk-from', ROOT / 'main.lua',
                                            '--target', 'web', '-o'])
            compiled = Path(command[-1]).parent
            self.assertEqual(Path(command[-1]).name, 'index')
            self.assertNotEqual(compiled, target, 'finish the build before replacing the live output')
            staged = Path(env['ZIRAN_WEB_ASSETS'])
            self.assert_player_files(staged)
            self.assertFalse((staged / 'stale.data').exists())
            for name, content in {'index.html': b'<title>Ziran</title>',
                                  'index.js': b"fetch('index-web.zx'); fetch('index.wasm'); fetch('index.data');",
                                  'index.wasm': bytes((0, 97, 115, 109)), 'index.data': b'assets',
                                  'index-web.zx': b'ZX01fixture'}.items():
                (compiled / name).write_bytes(content)

        with patch.object(player, 'compiler', return_value=compiler), patch.object(player, 'run', side_effect=build):
            self.assertEqual(player.web(target), target)
        page = (target / 'index.html').read_text()
        self.assertIn('<title>Shovey', page)
        receipt = json.loads((target / 'build.json').read_text())
        self.assertEqual(receipt['entry'], 'main.lua')
        self.assertEqual(receipt['id'], 'arcade.shovey-player')
        self.assertEqual(receipt['version'], player.release()['version'])
        self.assertEqual(receipt['revision'], subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip())
        self.assertFalse(receipt['island_bundled'])
        prefix = 'runtime-' + receipt['runtime_sha256'][:24] + '-'
        self.assertEqual(receipt['runtime_entry'], prefix + 'index.js')
        self.assertEqual(receipt['image'], prefix + 'index-web.zx')
        # A deploy can still serve the previous fixed-name page and entry, so
        # they never name the hashed runtime; they resolve the entry from the
        # no-cache receipt, which deploy and release checks verify fresh.
        self.assertNotIn(receipt['runtime_entry'], page)
        self.assertIn('receipt.runtime_entry', page)
        self.assertIn("fetch(new URL('build.json'", page)
        boot = (target / 'index.js').read_text()
        self.assertNotIn(receipt['runtime_entry'], boot)
        self.assertIn("fetch(new URL('build.json', import.meta.url)", boot)
        headers = (target / '_headers').read_text()
        self.assertIn('Access-Control-Allow-Origin: *', headers)
        for name in ('/', '/index.html', '/index.js', '/build.json'):
            self.assertIn(name + '\n  Cache-Control: no-cache\n', headers)
        self.assertEqual(set(receipt['files']), {
            'index.html', 'index.js', '_headers', 'icon-192.png', 'logo.png', 'manifest.webmanifest',
            'privacy.html', 'title-landscape.jpg', 'title-portrait.jpg', 'classic-board.png',
            *(prefix + name for name in ('index.js', 'index.wasm', 'index.data', 'index-web.zx'))})
        rewritten = (target / receipt['runtime_entry']).read_text()
        for name in ('index-web.zx', 'index.wasm', 'index.data'):
            self.assertIn(prefix + name, rewritten)
        for name, info in receipt['files'].items():
            self.assertEqual(info, dict(bytes=(target / name).stat().st_size, sha256=player.digest(target / name)))

    def test_android_entry_and_signing_are_specific_to_each_edition(self):
        compiler = self.root / 'current sdk' / 'ziran'
        build_script = compiler.parent / 'android/build.sh'
        build_script.parent.mkdir(parents=True)
        build_script.touch()
        prepare_script = compiler.parent / 'modules/audio/prepare-android.sh'
        deps = self.root / 'cross libraries'
        version = player.release()
        for edition, mode, entry, signing in (
            ('direct', 'direct', 'main.lua', 'debug'),
            ('direct', 'offline', 'main.lua', 'debug'),
            ('direct', 'release', 'main.lua', 'unsigned'),
            ('fdroid', 'fdroid', 'main-fdroid.lua', 'unsigned'),
            ('gplay', 'gplay', 'main-gplay.lua', 'unsigned'),
            ('gplay', 'bundle', 'main-gplay.lua', 'unsigned'),
        ):
            with self.subTest(mode=mode):
                output = self.root / f'{mode}-output.{"aab" if mode == "bundle" else "apk"}'
                args = argparse.Namespace(offline=mode == 'offline', release=mode == 'release', fdroid=mode == 'fdroid', gplay=mode == 'gplay', bundle=mode == 'bundle',
                                          output=output, abis='armeabi-v7a,arm64-v8a',
                                          application_id=None if mode == 'offline' else 'xyz.waozi.shovey.fixture')

                def build(command, *, env):
                    if Path(command[0]).name == 'zipalign':
                        self.assertEqual(edition, 'fdroid')
                        self.assertEqual(command[1:4], ['-P', '16', '4'])
                        with player.ZipFile(command[4]) as archive:
                            self.assertEqual(archive.namelist(), ['classes.dex', 'lib/arm64-v8a/libziran.so'])
                            self.assertTrue(all(item.date_time == (1980, 1, 1, 0, 0, 0) for item in archive.infolist()))
                        command[4].rename(command[5])
                        return
                    if command == ['sh', prepare_script]:
                        self.assertEqual(env['ZIRAN_ANDROID_DEPS'], str(deps))
                        self.assertEqual(env['ZIRAN_ANDROID_ABIS'], 'armeabi-v7a arm64-v8a')
                        for abi in env['ZIRAN_ANDROID_ABIS'].split():
                            metadata = deps / abi / 'lib/pkgconfig'
                            metadata.mkdir(parents=True)
                            for package in ('opusfile', 'vorbisfile', 'samplerate'):
                                (metadata / (package + '.pc')).touch()
                        return
                    self.assertEqual(command, ['sh', build_script, 'build', ROOT / entry])
                    self.assertEqual(env['ZIRAN_ANDROID_EDITION'], 'standard' if edition == 'direct' else edition)
                    self.assertEqual(env['ZIRAN_ANDROID_SIGNING'], signing)
                    self.assertEqual(env['ZIRAN_ANDROID_PACKAGE'], args.application_id or 'xyz.waozi.shovey.offline')
                    self.assertEqual(env['ZIRAN_ANDROID_ABIS'], 'armeabi-v7a arm64-v8a')
                    self.assertEqual(env['ZIRAN_ANDROID_VERSION_NAME'], version['version'])
                    self.assertEqual(env['ZIRAN_ANDROID_VERSION_CODE'], str(version['version_code']))
                    self.assertEqual(env['ZIRAN_ANDROID_TARGET_SDK'], '36')
                    self.assertEqual(env['ZIRAN_ANDROID_BUNDLE' if mode == 'bundle' else 'ZIRAN_ANDROID_APK'], str(output))
                    manifest = XML.parse(env['ZIRAN_ANDROID_MANIFEST']).find('application')
                    self.assertEqual(manifest.get(ANDROID + 'debuggable'), 'true' if signing == 'debug' else None)
                    if mode == 'offline':
                        tree = XML.parse(env['ZIRAN_ANDROID_MANIFEST'])
                        internet = tree.find(f"uses-permission[@{ANDROID}name='android.permission.INTERNET']")
                        self.assertEqual(internet.get('{http://schemas.android.com/tools}node'), 'remove')
                    assets = Path(env['ZIRAN_ANDROID_ASSETS'])
                    self.assert_player_files(assets, private=mode == 'direct')
                    receipt = json.loads((assets / env['ZIRAN_ANDROID_RECEIPT']).read_text())
                    self.assertEqual(receipt, dict(id='arcade.shovey-player', entry=entry, version=version['version'],
                                                   edition=edition, save_identity='arcade.shovey', island_bundled=False))
                    self.assertFalse(list(assets.rglob('wrap.sh')))
                    self.assertFalse(list(assets.rglob('*test-driver*')))
                    if edition == 'fdroid':
                        with player.ZipFile(output, 'w') as archive:
                            archive.writestr('lib/', b'')
                            archive.writestr('lib/arm64-v8a/libziran.so', b'library')
                            archive.writestr('classes.dex', b'dex')

                with patch.dict(os.environ, XDG_CACHE_HOME=str(self.root / 'cache'), SHOVEY_TEST_DRIVER='1',
                                ZIRAN_ANDROID_DEPS=str(deps)), \
                     patch.object(player, 'compiler', return_value=compiler), patch.object(player, 'run', side_effect=build) as runner:
                    player.android(args)
                    self.assertEqual(runner.call_count, 2 if mode in ('direct', 'fdroid') else 1)


def providers(ziran):
    """Compile the current locked provider graph and inspect the real delivery artifacts."""
    compiler = Path(ziran).resolve(strict=True)
    if compiler == ROOT / 'scripts/ziran.sh':
        compiler = player.compiler()
    env = dict(os.environ, ZIRAN=str(compiler), EMCC_CORES='1', HARMONY_DESKTOP_RECOVERY='0')
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER', 'GDK_DISPLAY'):
        env.pop(key, None)
    with tempfile.TemporaryDirectory(prefix='shovey-provider-test-') as directory:
        root = Path(directory)
        image = root / 'shovey.zx'
        subprocess.run([compiler, 'build', 'main.lua', '-o', image], cwd=ROOT, env=env, check=True)
        player.check_image(image)
        inspection = subprocess.check_output([compiler, 'inspect', image], cwd=ROOT, env=env, text=True)
        for entry in ('game/player.lua', 'game/profile/account.lua', 'game/profile/entity_profile.lua'):
            assert entry in inspection, entry
        # The entry itself is in the image's source table. Inspect lists imports.
        with image.open('rb') as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as data:
            assert data.find(b'main.lua') >= 0, 'Missing production entry'
            for probe in (b'tests/web_player_probe.lua', b'tests.profileControls', b'tests.sha256'):
                assert data.find(probe) < 0, f'Production image includes {probe}'
        browser = root / 'web'
        with patch.dict(os.environ, env, clear=True), patch.object(player, 'OUT', root):
            player.web(browser)
        receipt = json.loads((browser / 'build.json').read_text())
        assert 'index.html' in receipt['files'] and receipt['image'] in receipt['files']
        for name, info in receipt['files'].items():
            assert info['bytes'] == (browser / name).stat().st_size and info['sha256'] == player.digest(browser / name), name
            assert info['bytes'] <= PAGES_LIMIT, name
        wasm_files = list(browser.glob('*.wasm'))
        assert wasm_files, 'The actual browser player has a WebAssembly runtime'
        for path in wasm_files:
            with path.open('rb') as wasm:
                assert wasm.read(4) == bytes((0, 97, 115, 109))
        player.check_image(browser / receipt['image'])
        print('Current Shovey ZX01 and WebAssembly provider builds, asset sizes and receipt hashes passed')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--providers', action='store_true')
    parser.add_argument('--ziran', default=str(ROOT / 'scripts/ziran.sh'))
    args = parser.parse_args()
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(PlayerArtifactsTest)
    if not unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful():
        raise SystemExit(1)
    if args.providers:
        providers(args.ziran)
