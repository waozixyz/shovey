"""Watch the first download question, then play the authored route with real taps."""
import json
import time

from native_player_ui import CONTROLS, ROOT, arguments, checkpoint, session
from shovey_standalone_ui_test import displayed_cell

QUESTION = 'Download new levels when they come out?'
STEPS = ((-1, 0), (0, -1), (1, 0), (0, 1))


def tap_route(player, route):
    for number, letter in enumerate(route, 1):
        frame = player.frame()
        grid = frame['grid']
        column, row = displayed_cell(frame)
        assert not grid['wide'], 'The tap route uses the portrait board'
        delta_x, delta_y = STEPS[int(letter)]
        cell = grid['w'] / 12
        player.point(grid['x'] + (column + delta_x + .5) * cell,
                     grid['y'] + (row + delta_y + .5) * cell)
        saved = player.wait(lambda frame: frame['moves'] == number, f'Tap {number} did not settle')
        player.saved_campaign(saved)


def main():
    args = arguments().parse_args()
    route = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
    with session(args) as player:
        with player.run():
            player.size(390, 844)
            cover = player.game.screenshot()
            player.click('Level 1' if player.target('Level 1') else 'Play')
            player.wait(lambda frame: QUESTION in frame['labels'] and frame['level'] == 1 and frame['grid'],
                        'The first-level download question never opened over the board')
            player.changed_picture(cover, 'Unpacked first level never appeared')
            for _ in range(40):
                frame = player.frame()
                assert QUESTION in frame['labels'] and frame['grid'] and frame['level'] == 1
                player.game.alive()
                time.sleep(.05)
            player.click('Not now')
            player.saved('level-updates', b'off')
            player.dismiss_guide()
            player.presented()
            fresh = player.page('play')
            assert fresh['moves'] == 0
            assert QUESTION not in player.page('play')['labels']
            before = player.game.screenshot()
            tap_route(player, route)
            player.wait(lambda frame: 'Level 1 complete' in frame['labels'], 'The win never opened results')
            player.changed_picture(before, 'The unpacked game never drew the result')
            player.click('Next')
            second = player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == 2,
                                 'Next did not open Level 2')
            assert second['moves'] == 0 and 'Level 1 complete' not in second['labels']
            player.saved_campaign(second)
            assert checkpoint(player.record('local.campaign'))[1][:1] == b'1'
            player.click(CONTROLS + 'back.png')
            player.page('title')
            player.click('levels')
            frame = player.page('levels')
            assert player.target('level-2', frame), 'The selector must expose the newly opened Level 2'
        with player.run():
            player.saved('level-updates', b'off')
            player.click('Level 2')
            reopened = player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == 2,
                                   'The unpacked player did not resume Level 2')
            assert QUESTION not in reopened['labels']
            player.assert_guest()
    print(f'Unpacked level change holds the download question, accepts all {len(route)} taps and resumes Level 2')


if __name__ == '__main__':
    main()
