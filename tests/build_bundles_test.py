#!/usr/bin/env python3
"""Exercise portable player data alongside external catalog entries."""
import hashlib
import importlib.util
import json
import os
import re
from pathlib import Path
import struct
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


def image_bytes(body):
    return struct.pack('<4sIII', b'ZX01', 1, 16 + len(body), 7) + body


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
            path.write_bytes(image_bytes(b'current game'))
            return path

        with patch.object(player, 'build_image', side_effect=compile_image) as compiler, \
             patch.object(player.subprocess, 'check_output', return_value='a' * 40):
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
        self.assertEqual(receipt['format'], 'ZX01')
        self.assertEqual(receipt['save_identity'], 'arcade.shovey')
        self.assertFalse(receipt['island_bundled'])
        self.assertEqual(private.read_bytes(), b'private build')
        with ZipFile(self.assets) as archive:
            self.assertEqual(set(archive.namelist()), set(self.paths))
            for name in self.paths:
                self.assertEqual(archive.read(name), (self.root / name).read_bytes())

    def test_asset_archive_ignores_checkout_metadata(self):
        before = player.digest(player.asset_archive())
        asset = self.root / self.paths[0]
        os.utime(asset, (1000000000, 1000000000))
        asset.chmod(0o700)
        self.assertEqual(player.digest(player.asset_archive()), before)
        asset.write_bytes(b'changed')
        self.assertNotEqual(player.digest(player.asset_archive()), before)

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
        self.image.write_bytes(image_bytes(b'corrupt game'))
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
        self.temp = tempfile.TemporaryDirectory(prefix='bundle-catalog-')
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
        if command[0] == 'python3':
            self.assertEqual(Path(command[1]).name, 'prepare-guest-resources.py')
            return
        self.commands.append(command)
        Path(command[command.index('-o') + 1]).write_bytes(image_bytes(b'fixture'))

    def build(self):
        builder.build(self.root / 'ziran')

    def test_external_descriptor_is_not_read_or_embedded(self):
        # A current command-driven guest declares its drawing and storage host;
        # the geometry-only hostedView entry is not a standalone game renderer.
        catalog = json.loads((ROOT / 'src/catalog.json').read_text())
        minimum_host = catalog['host_api']
        self.assertEqual(minimum_host, 1)
        self.assertEqual(catalog['runtime']['contract'], 'ziran/app/protocol')
        self.assertEqual(catalog['runtime']['drawing'], 'love')
        adapter = ROOT / catalog['runtime']['adapter']
        self.assertTrue(adapter.is_file())
        self.assertIn('function host.create', adapter.read_text())
        protocol = (ROOT / 'src/player/protocol.ts').read_text()
        for mode in (2, 3, 4, 5):
            self.assertIn(f'v.mode === {mode}', protocol)
        descriptor = dict(catalog, name='public', assets='art', locales='locales',
                          locale_prefix='game.', source='game.tsx', preview='preview.png')
        self.write('public/catalog.json', json.dumps(descriptor))
        self.write('art/marker.txt', 'public art')
        self.write('locales/en.txt', '[game.title]\nPublic game\n---\n')
        self.write('game.tsx', 'fixture source')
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
        self.assertIn(str(self.root / 'game.tsx'), command)
        self.assertNotIn('--retain', command)
        packed = json.loads((self.root / 'build/games/public.json').read_text())
        self.assertEqual(packed['host_api'], minimum_host)
        self.assertEqual(packed['source'], 'game.tsx')
        self.assertEqual(packed['sha256'], hashlib.sha256(image_bytes(b'fixture')).hexdigest())
        self.assertEqual(packed['runtime'], catalog['runtime'])
        blocks, values = builder.translations(descriptor)
        self.assertEqual(json.loads(values)['en']['game.title'], 'Public game')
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
