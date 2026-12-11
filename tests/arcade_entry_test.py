#!/usr/bin/env python3
"""Verify the current standalone and portable Shovey entry points."""
import hashlib
import json
from pathlib import Path

from native_player_ui import CONTROLS, ROOT, arguments, checkpoint, session, until
from shovey_standalone_ui_test import map_open


def image(receipt, path):
    assert path.stat().st_size == receipt['bytes'], path
    with path.open('rb') as stream:
        assert stream.read(4) == b'ZX02', path
        stream.seek(0)
        assert hashlib.file_digest(stream, 'sha256').hexdigest() == receipt['sha256'], path


def check_packages(collection, guests):
    player = json.loads((collection / 'shovey.json').read_text())
    assert player['id'] == 'arcade.shovey-player' and player['save_identity'] == 'arcade.shovey', player
    assert player['entry'] == 'main.lua' and player['format'] == 'ZX02' and not player['island_bundled'], player
    image(player, collection / 'shovey.zx')
    catalog = json.loads((ROOT / 'apps.json').read_text())
    assert catalog['id'] == player['id']
    assert {app['manifest'] for app in catalog['apps'] if app.get('enabled', True)} == {
        'src/catalog.json', 'src/editor/catalog.json'}
    for name, manifest in (('shovey', 'src/catalog.json'), ('shovey-editor', 'src/editor/catalog.json')):
        child = json.loads((guests / f'{name}.json').read_text())
        expected = json.loads((ROOT / manifest).read_text())
        assert child['id'] == expected['id'] == 'arcade.' + name
        assert child['source'] == expected['source']
        assert child['runtime'] == {
            'format': 'ZX02', 'contract': 'ziran/app/protocol', 'minimum_api': 1,
            'drawing': 'love', 'broker': 'shovey-host', 'adapter': 'game/player_host.lua'}
        assert child['image'] == name + '.zx'
        image(child, guests / child['image'])
    assert not (guests / 'shovey-island.zx').exists()
    assert not (guests / 'shovey-island-editor.zx').exists()


def title(player):
    frame = player.wait(lambda frame: frame['page'] == 'title' and player.target('levels', frame),
                        'Classic cover did not open')
    assert any(name.endswith('/shovey-logo.png') for name in frame['art']), frame['art']
    assert not any(label in ('Testing', 'Shovey Editor', 'Download', 'Install') for label in frame['labels'])
    player.presented()
    return frame


def direct_route(args):
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            title(player)
            assert map_open(player)['mapLevel'] == 1
            player.presented()
            player.click('Play')
            player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == 1, 'Map did not start Level 1')
            player.dismiss_guide()
            player.presented()
            for width, height in ((960, 600), (480, 820)):
                frame = player.size(width, height)
                assert frame['page'] == 'play' and frame['level'] == 1 and frame['grid']

                def painted():
                    picture = player.game.screenshot(full=True)
                    return picture.size == (width, height) and sum(hi - lo for lo, hi in picture.getextrema()) > 120

                until(painted, f'Unpacked board did not draw at {width}×{height}')
            moved = player.move()
            before = checkpoint(player.record('local.campaign'))
            player.click(CONTROLS + 'back.png')
            frame = player.wait(lambda frame: frame['page'] in ('map', 'levels') and frame,
                                'The board did not return to its level navigation')
            if frame['page'] == 'map':
                player.key('Escape')
                player.page('levels')
            player.key('Escape')
            title(player)
        with player.run():
            title(player)
            player.click('Level 1')
            restored = player.page('play')
            assert (restored['level'], restored['moves'], restored['cell']) == (1, moved['moves'], moved['cell'])
            player.saved_campaign(restored)
            assert checkpoint(player.record('local.campaign')) == before
            player.assert_guest()
    print('Standalone artwork title, world map entry, both gameplay orientations and exact board resume passed')


def main():
    parser = arguments()
    parser.add_argument('--collection', type=Path, default=ROOT / 'build')
    parser.add_argument('--guests', type=Path, default=ROOT / 'build/games')
    args = parser.parse_args()
    check_packages(args.collection, args.guests)
    direct_route(args)


if __name__ == '__main__':
    main()
