"""Verify the unpacked Windows player with real Wine input and persisted records."""
from native_player_ui import CONTROLS, arguments, checkpoint, session


def main():
    args = arguments(windows=True).parse_args()
    with session(args, windows=True) as player:
        with player.run():
            cover = player.game.screenshot()
            player.select_classic()
            player.click('Not now')
            player.saved('level-updates', b'off')
            player.dismiss_guide()
            assert player.frame()['grid']
            player.changed_picture(cover, 'Windows did not draw the Classic board')
            player.audio()
            fresh = player.record('local.campaign')
            moved = player.move()
            saved = checkpoint(player.record('local.campaign'))
            assert player.record('local.campaign') != fresh
            player.click(CONTROLS + 'back.png')
            player.page('levels')
            player.key('Escape')
            player.page('title')
            player.assert_guest()
        with player.run():
            player.click('Level 1')
            resumed = player.page('play')
            assert resumed['cell'] == moved['cell'] and resumed['moves'] == moved['moves']
            assert checkpoint(player.record('local.campaign')) == saved
            player.assert_guest()
    print('Unpacked Windows player: Classic, controls, mute/unmute, offline settings and a saved move across launch passed')


if __name__ == '__main__':
    main()
