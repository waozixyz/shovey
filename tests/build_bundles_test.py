#!/usr/bin/env python3
"""Exercise portable player data alongside external catalog entries."""
import hashlib
import importlib.util
import json
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import player

bundle_spec = importlib.util.spec_from_file_location('build_bundles', ROOT / 'scripts/build-bundles.py')
builder = importlib.util.module_from_spec(bundle_spec)
bundle_spec.loader.exec_module(builder)

spec = importlib.util.spec_from_file_location('native_payloads', ROOT / 'scripts/native-payloads.py')
native_payloads = importlib.util.module_from_spec(spec)
spec.loader.exec_module(native_payloads)


class PlayerPayloadTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory(prefix='shovey-bundle-test-')
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.out = self.root / 'build'
        self.out.mkdir()
        self.paths = ('levels/approved.json', 'assets/player/shovey-editor-portrait.jpg')
        for name in self.paths:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name)
        (self.root / 'version.json').write_text('{"version":"test"}')
        for key, value in dict(ROOT=self.root, OUT=self.out, ENTRY=self.root / 'main.lua',
                               public_assets=lambda: map(Path, self.paths)).items():
            override = patch.object(player, key, value)
            override.start()
            self.addCleanup(override.stop)
        self.image = self.out / 'shovey.zx'
        self.assets = self.out / 'shovey-assets.zip'
        self.receipt = self.out / 'shovey.json'

    def build(self):
        def compile_image(source, path):
            self.assertEqual(source, self.root / 'main.lua')
            path.write_bytes(b'ZX02current game')
            return path

        with patch.object(player, 'build_image', side_effect=compile_image) as compiler:
            self.assertEqual(player.collection(), self.image)
            compiler.assert_called_once()
        return player.checked_collection()

    def test_single_public_entry_leaves_external_package_unread_and_untouched(self):
        catalog = {'apps': [{'manifest': 'private/missing.json', 'external': True}]}
        (self.root / 'apps.json').write_text(json.dumps(catalog))
        private = self.out / 'shovey-island.zx'
        private.write_bytes(b'private build')
        receipt = self.build()
        self.assertEqual(receipt['entry'], 'main.lua')
        self.assertEqual(receipt['format'], 'ZX02')
        self.assertEqual(receipt['save_identity'], 'arcade.shovey')
        self.assertFalse(receipt['island_bundled'])
        self.assertEqual(private.read_bytes(), b'private build')
        with ZipFile(self.assets) as archive:
            self.assertEqual(set(archive.namelist()), set(self.paths))
            for name in self.paths:
                self.assertEqual(archive.read(name), (self.root / name).read_bytes())

    def test_portable_payload_verification_staging_and_corruption(self):
        receipt = self.build()
        native = self.root / 'native'
        player.stage_collection_data(native, receipt)
        for name in ('shovey.zx', 'shovey.json', 'shovey-assets.zip'):
            self.assertEqual((native / name).read_bytes(), (self.out / name).read_bytes())
        malformed = dict(receipt, island_bundled=True)
        self.receipt.write_text(json.dumps(malformed))
        with self.assertRaisesRegex(ValueError, 'contract differs'):
            player.checked_collection()
        self.receipt.write_text(json.dumps(dict(receipt, version='old')))
        with self.assertRaisesRegex(ValueError, 'not this release'):
            player.checked_collection()
        self.receipt.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(ValueError, 'receipt changed'):
            player.stage_collection_data(self.root / 'other', malformed)

        cache = self.root / 'portable'
        native_payloads.save(cache, 'a' * 40)
        self.assertFalse(native_payloads.restore(self.root / 'missing', 'a' * 40))
        with self.assertRaisesRegex(ValueError, 'another source revision'):
            native_payloads.restore(cache, 'b' * 40)
        self.assets.unlink()
        self.assertTrue(native_payloads.restore(cache, 'a' * 40))
        original = self.assets.read_bytes()
        (cache / self.assets.name).write_bytes(b'corrupt public assets')
        with self.assertRaisesRegex(ValueError, 'Portable payload changed'):
            native_payloads.restore(cache, 'a' * 40)
        self.assertEqual(self.assets.read_bytes(), original)
        self.image.write_bytes(b'ZX02corrupt game')
        with self.assertRaisesRegex(ValueError, 'Portable game image changed'):
            player.checked_collection()

    def test_resealed_assets_cannot_add_external_or_duplicate_resources(self):
        receipt = self.build()
        with ZipFile(self.assets, 'a') as archive:
            archive.writestr('assets/paid/shovey-island.zx', 'external content')
        receipt['assets_sha256'] = hashlib.sha256(self.assets.read_bytes()).hexdigest()
        self.receipt.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(ValueError, 'differ from the public asset set'):
            player.checked_collection()
        player.asset_archive()
        with ZipFile(self.assets, 'a') as archive:
            with self.assertWarns(UserWarning):
                archive.writestr(self.paths[0], 'another copy')
        receipt['assets_sha256'] = hashlib.sha256(self.assets.read_bytes()).hexdigest()
        self.receipt.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(ValueError, 'differ from the public asset set'):
            player.checked_collection()


class BundleCatalogTest(unittest.TestCase):
    def setUp(self):
        work = ROOT / 'work'
        work.mkdir(exist_ok=True)
        subprocess.run(['git', 'check-ignore', '-q', str(work)], cwd=ROOT, check=True)
        self.temp = tempfile.TemporaryDirectory(prefix='bundle-catalog-', dir=work)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.addCleanup(patch.stopall)
        patch.object(builder, 'ROOT', self.root).start()
        self.commands = []
        patch.object(builder.subprocess, 'check_output', return_value=str(self.root / 'dependency')).start()
        patch.object(builder.subprocess, 'run', side_effect=self.compile).start()

    def write(self, name, value):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(value)
        return path

    def compile(self, command, **kwargs):
        self.commands.append(command)
        Path(command[command.index('-o') + 1]).write_bytes(b'ZX\0\0fixture')

    def build(self):
        builder.build(*[self.root / name for name in ('toolchain', 'kryon', 'apps', 'mingcute')])

    def test_external_descriptor_is_not_read_or_embedded(self):
        # ZX29 packages must reject older executable-format hosts before entry.
        minimum_host = json.loads((ROOT / 'src/catalog.json').read_text())['host_api']
        self.assertEqual(minimum_host, 50)
        # The standalone player must run the host the catalogs require, or it
        # refuses its own games as an unverifiable child.
        host = re.search(r'^PLAYER_HOST_API :: (\d+)$', (ROOT / 'src/player_host.zi').read_text(), re.M)
        self.assertEqual(int(host[1]), minimum_host)
        descriptor = dict(name='public', assets='art', locales='locales', locale_prefix='game.',
                          entry='game:Entry', source='game.zi', preview='preview.png', host_api=minimum_host)
        self.write('public/catalog.json', json.dumps(descriptor))
        self.write('art/marker.txt', 'public art')
        self.write('locales/en.txt', '[game.title]\nPublic game\n---\n')
        self.write('game.zi', 'fixture source')
        preview = self.root / 'preview.png'
        preview.write_bytes(b'\x89PNG\r\n\x1a\nfixture preview')
        # A public external entry need not even have a local descriptor/source.
        # Existing private build outputs belong to their separate build path.
        private = self.write('build/games/private.zx', 'preserved private output')
        self.write('apps.json', json.dumps(dict(apps=[
            dict(manifest='public/catalog.json'),
            dict(manifest='private/missing.json', external=True),
        ])))
        self.build()
        self.assertEqual(len(self.commands), 1)
        command = self.commands[0]
        self.assertIn(str(self.root / 'game.zi'), command)
        self.assertNotIn('--retain', command)
        self.assertEqual((self.root / 'build/game-assets/public/assets/public/marker.txt').read_text(), 'public art')
        packed = json.loads((self.root / 'build/game-assets/public/assets/public/catalog.json').read_text())
        self.assertEqual(packed['host_api'], minimum_host)
        self.assertIn('Public game', (self.root / 'build/game-generated/public/translations.zi').read_text())
        self.assertEqual((self.root / 'build/games/public-preview.png').read_bytes(), preview.read_bytes())
        self.assertEqual(private.read_text(), 'preserved private output')
        self.assertFalse((self.root / 'build/game-assets/private').exists())
        self.assertFalse((self.root / 'build/game-generated/private').exists())

    def test_packed_title_covers_are_kept_without_duplicate_authoring_art(self):
        rules = json.loads((ROOT / 'src/bundle.json').read_text())
        self.write('src/bundle.json', json.dumps(rules))
        staged = self.root / 'staged'
        names = ('title-portrait.png', 'title-landscape.png', 'logo.png',
                 'editor-portrait.png', 'editor-landscape.png')
        for name in names:
            self.write('staged/assets/shovey/' + name, 'fixture picture')
        self.write('staged/assets/shovey/title/shovey-editor-portrait.jpg', 'shared title cover')
        packed = builder.bundle_assets('src/catalog.json', 'shovey', staged, True) / 'shovey'
        self.assertEqual({p.name for p in packed.iterdir()}, {'title'})
        self.assertEqual((packed / 'title/shovey-editor-portrait.jpg').read_text(), 'shared title cover')

    def test_locale_entries_after_blank_lines_are_kept(self):
        self.write('locales/en.txt', '[game.one]\nOne\n---\n\n[game.two]\nLevel % complete\n---\n\n\n[game.three]\nThree\n---\n')
        blocks, code = builder.translations(dict(locales='locales', locale_prefix='game.'))
        self.assertEqual(blocks['en.txt'], '[game.one]\nOne\n---\n[game.two]\nLevel % complete\n---\n[game.three]\nThree\n---\n')
        for text in ('One', 'Level % complete', 'Three'):
            self.assertIn(text, code)

    def test_invalid_local_descriptor_still_fails(self):
        self.write('apps.json', json.dumps(dict(apps=[dict(manifest='broken.json')])))
        self.write('broken.json', json.dumps(dict(name='broken')))
        with self.assertRaisesRegex(KeyError, 'assets'):
            self.build()
        self.assertEqual(self.commands, [])


if __name__ == '__main__':
    unittest.main()
