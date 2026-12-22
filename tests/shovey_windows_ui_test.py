"""Verify the unpacked Windows player with real Wine input and persisted records."""
import json

from native_player_ui import CONTROLS, ROOT, arguments, checkpoint, session
from shovey_standalone_ui_test import ARROWS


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
            # Play the whole first level, from its first move to Next.
            player.click(CONTROLS + 'restart.png')
            restarted = player.wait(lambda frame: frame['moves'] == 0, 'Restart left moves in the board')
            player.saved_campaign(restarted)
            route = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
            turned = 3 if restarted['grid']['wide'] else 0
            for direction in route[:-1]:
                # Each move must also reach the Windows program's own save.
                player.move(lambda: player.key(ARROWS[(int(direction) + turned) % 4]))
            player.key(ARROWS[(int(route[-1]) + turned) % 4])
            player.wait(lambda frame: 'Level 1 complete' in frame['labels'], 'Level 1 result missing')
            player.click('Next')
            player.saved_campaign(player.wait(lambda frame: frame['level'] == 2 and frame['page'] == 'play',
                                              'Next did not open Level 2'))
            player.assert_guest()
    print('Unpacked Windows player: Classic, controls, mute/unmute, offline settings, a saved move across launch and all of Level 1 passed')


if __name__ == '__main__':
    main()
