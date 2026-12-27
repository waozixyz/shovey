"""Run bundled Classic with updates declined and open guest Profile on a private display."""
from native_player_ui import CONTROLS, arguments, session


def main():
    parser = arguments()
    parser.add_argument('--profile-only', action='store_true')
    args = parser.parse_args()
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            cover = player.game.screenshot()
            assert not player.target('leaderboard')
            if not args.profile_only:
                player.select_classic()
                player.dismiss_guide()
                frame = player.page('play')
                assert frame['grid'] and frame['count'] == 175
                assert not any('Request rejected' in label or 'Download' in label for label in frame['labels'])
                player.presented()
                player.key('Escape')
                player.page('levels')
                player.presented()
                player.key('Escape')
                player.page('title')
                assert not player.target(CONTROLS + 'restart.png')
            player.presented()
            player.click('profile')
            profile = player.page('profile')
            controls = profile['profileControls']
            assert any(node['id'] == 'entity-create-account' for node in controls), controls
            assert any(node['id'] == 'entity-invite-code' for node in controls)
            assert not any('shovey-portrait.jpg' in asset for asset in profile['art'])
            player.changed_picture(cover, 'Unpacked player did not draw Profile')
            player.key('Escape')
            player.page('title')
            player.saved('level-updates', b'off')
            player.assert_guest()
    print('Unpacked Linux player: offline Classic, Levels and title history, and guest Profile passed')


if __name__ == '__main__':
    main()
