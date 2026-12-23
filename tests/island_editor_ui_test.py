"""Exercise the compiled Island editor through the unpacked player."""
import hashlib
import json
from pathlib import Path

from native_player_ui import ROOT, arguments, pixels_differ, session, until

WIDTH, HEIGHT = 480, 820
BOARD_RECORD = 'island/island-1'
CAVE_CELL, START_CELL = 12 * 12 + 6, 8 * 12 + 6


def stage_guest(player, bundle, descriptor):
    data = bundle.read_bytes()
    metadata = descriptor.read_bytes()
    receipt = json.loads(metadata)
    assert receipt['format'] == 'ZX01' and data.startswith(b'ZX01')
    assert receipt['bytes'] == len(data) and receipt['sha256'] == hashlib.sha256(data).hexdigest()
    files = {
        'build/shovey-island.zx': data,
        'build/shovey-island.json': metadata,
    }
    for cover in ('portrait.jpg', 'landscape.jpg', 'logo.png'):
        path = f'assets/player/shovey-island-{cover}'
        files[path] = (ROOT / path).read_bytes()
    player.seed(**files)
    for window in (player.probe, player.game):
        window.environment['SHOVEY_LOCALDEV_ISLAND'] = '1'


def header(player):
    return player.game.screenshot(full=True).crop((0, 0, WIDTH, 82))


def board(player):
    record = player.record(BOARD_RECORD)
    return bytes.fromhex(record.decode()) if len(record) == 1440 else b''


def main():
    parser = arguments()
    parser.add_argument('--bundle', type=Path, required=True, help='Current private Island ZX01 package')
    parser.add_argument('--descriptor', type=Path, help='Descriptor next to the bundle by default')
    args = parser.parse_args()
    with session(args) as player:
        stage_guest(player, args.bundle, args.descriptor or args.bundle.with_suffix('.json'))
        with player.run():
            player.size(WIDTH, HEIGHT)
            player.click('next-cover')
            player.wait(lambda f: player.target('Play', f) and any('shovey-island-' in path for path in f['art']),
                        'Missing the available Island cover')
            player.click('Play')
            player.page('island')
            player.presented()
            game_header = header(player)
            player.key('Escape')
            player.page('title')
            player.click('next-cover')
            player.click('Open')
            frame = player.page('editor')
            assert {'Classic', 'Play'} <= set(frame['labels']), frame['labels']
            assert not any('Unlock' in label for label in frame['labels'])
            player.click('Play')
            player.page('island')
            player.presented()
            assert pixels_differ(game_header, header(player), 3), 'Island opened as a game from its editor card'

            edit_header = header(player)
            player.point(418, 26)
            until(lambda: pixels_differ(edit_header, header(player), 2), 'Island test play did not change the toolbar')
            player.presented()
            player.point(56, 26)
            until(lambda: not pixels_differ(edit_header, header(player), 2), 'Edit did not return to the Island board')

            # Paint a Cave floor tile on the lower half of the board.
            player.point(32, 707)
            player.point(250, 355)
            floor = until(lambda: board(player)[CAVE_CELL:CAVE_CELL + 1] == b'\x96' and player.record(BOARD_RECORD),
                          'Painting did not persist Cave floor (kind 150)')
            player.saved(BOARD_RECORD, floor)

            # Once the board has a name field, the Objects tab and its first row are lower.
            palette = (8, 680, 472, 812)
            tiles = player.game.screenshot(full=True).crop(palette)
            player.point(358, 655)
            until(lambda: pixels_differ(tiles, player.game.screenshot(full=True).crop(palette), 3),
                  'Objects tab did not show its palette')
            selected = (104, 543, 140, 579)
            cave = player.game.screenshot(full=True).crop(selected)
            player.point(32, 703)
            until(lambda: pixels_differ(cave, player.game.screenshot(full=True).crop(selected), 3),
                  'The Shovey object did not become the active piece')
            player.point(250, 275)
            changed = until(lambda: board(player)[480 + START_CELL:481 + START_CELL] == b'\x38' and player.record(BOARD_RECORD),
                            'Objects did not move Shovey on the saved board')
            player.saved(BOARD_RECORD, changed)
            assert board(player)[CAVE_CELL] == 150 and board(player)[480 + 7 * 12 + 5] == 0

            player.presented()
            edit_header = header(player)
            player.point(30, 26)
            player.page('editor')
            player.presented()

            player.click('Levels')
            player.page('editor_levels')
            player.click('Shovey Island · Play')
            player.page('island')
            player.presented()
            player.point(358, 124)
            until(lambda: not pixels_differ(edit_header, header(player), 2), 'The saved Island draft did not reopen')
            assert player.record(BOARD_RECORD) == changed
            player.point(30, 26)
            player.page('editor_levels')
    print('Compiled Island editor passed Cave floor, Objects, test play, draft reopening and return to the public Editor')


if __name__ == '__main__':
    main()
