#!/usr/bin/env python3
"""Check the fixed Shovey title and embedded guest lifecycle."""
from pathlib import Path
import struct
import time

from arcade_entry_test import check_packages, title
from inbe_navigation_ui_test import exercise as hosted_route
from native_player_ui import CONTROLS, ROOT, arguments, session, xdo


def standalone_title(args):
    with session(args) as player:
        today = int(time.time() // 86400)
        claimed = struct.pack('<BHIBI', 1, 1, today, 1, 20)
        player.seed(**{'earned.shovey.daily-chest.guest.v1': b'c1:' + claimed.hex().encode()})
        with player.run():
            for width, height in ((960, 600), (480, 820)):
                player.size(width, height)
                title(player)
                windows = xdo('search', '--onlyvisible', '--pid', player.game.process.pid).split()
                assert windows == [player.game.window], 'The standalone title must use one player window'
                player.point(width * .8, height * .55, (width * .2, height * .55))
                frame = title(player)
                assert not any(player.target(action, frame) for action in ('Open', 'next-cover', 'previous-cover'))
                assert not any('shovey-editor' in path for path in frame['art'])
                assert 'assets/shovey/shop/dew.png' in frame['art']
                player.click('assets/shovey/shop/stall.png')
                player.page('shop')
                player.click('Dew')
                player.click('Buy Dew')
                player.wait(lambda frame: frame['page'] == 'profile' and any(
                    item['id'] == 'entity-dew-create-account' for item in frame['profileControls']),
                    'Shop did not open Dew')
                player.click('Back')
                assert player.target('Buy Dew', player.page('shop'))
                player.presented()
                player.click(CONTROLS + 'back.png')
                title(player)
                player.click('profile')
                player.wait(lambda frame: frame['page'] == 'profile' and any(
                    item['id'] == 'entity-create-account' for item in frame['profileControls']),
                    'Profile did not offer guest account actions')
                player.presented()
                player.click('Back')
                title(player)
                player.click('missions')
                player.page('rewards')
                player.presented()
                player.click(CONTROLS + 'back.png')
                frame = title(player)
                player.click('Level 1' if player.target('Level 1', frame) else 'Play')
                player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == 1,
                            'The cover did not open the Classic board')
                player.dismiss_guide()
                player.presented()
                player.key('Escape')
                title(player)
    print('Standalone title: fixed artwork, Dew, Missions, guest Profile, Play and Back passed in both orientations')


def main():
    parser = arguments()
    parser.add_argument('--collection', type=Path, default=ROOT / 'build')
    parser.add_argument('--images', type=Path, default=ROOT / 'build/games')
    parser.add_argument('--host', type=Path, help='Built tests/hosted_player_check.lua')
    parser.add_argument('--title-only', action='store_true', help='Exercise the standalone title in both orientations')
    args = parser.parse_args()
    if not args.title_only and args.host is None:
        parser.error('--host is required for the embedded lifecycle test')
    check_packages(args.collection, args.images)
    standalone_title(args)
    if not args.title_only:
        args.binary, args.vm = args.host, False
        hosted_route(args)


if __name__ == '__main__':
    main()
