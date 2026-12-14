"""Play an authored route through the unpacked player and inspect its saved result."""
import json
from pathlib import Path
import re
import time

from native_player_ui import CONTROLS, ROOT, arguments, session
from shovey_standalone_ui_test import ARROWS, open_levels, select_level


def translations():
    catalogs = sorted((ROOT / 'src/locales').glob('*.txt'))
    assert len(catalogs) == 12
    for catalog in catalogs:
        rows = dict(re.findall(r'\[([^\]]+)\]\n(.*?)\n---', catalog.read_text(), re.S))
        assert rows['shovey_result_complete'].count('%') == 1, catalog
        assert rows['shovey_result_score'] and rows['shovey_result_moves'], catalog


def solve(player, route, score):
    player.dismiss_guide()
    player.presented()
    orientation = 3 if player.page('play')['grid']['wide'] else 0
    for number, direction in enumerate(route, 1):
        player.key(ARROWS[(int(direction) + orientation) % 4])
        frame = player.wait(lambda frame: frame['moves'] == number, f'Route move {number} did not settle')
        player.saved_campaign(frame)
    labels = {'Level 1 complete', 'Score', str(score), '/ 1000'}
    result = player.wait(lambda frame: labels <= set(frame['labels']), 'Level 1 result missing')
    assert not any('Moves' in label or '★' in label or '☆' in label for label in result['labels'])
    assert player.target('Next', result)
    assert player.target(CONTROLS + 'levels.png', result)
    time.sleep(2)
    assert labels <= set(player.frame()['labels'])
    return labels


def main():
    parser = arguments()
    parser.add_argument('--route-file', type=Path, help='Copied Level 1 route with at most 8192 bytes')
    args = parser.parse_args()
    translations()
    route = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
    if args.route_file:
        assert args.route_file.stat().st_size <= 8192
        route = args.route_file.read_text().strip()
    assert route and set(route) <= set('0123'), route
    score = 1000 * 51 // max(51, len(route))

    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            select_level(player, 1)
            labels = solve(player, route, score)
            result_files = list(player.game.records.glob('local.result.*.1'))
            assert len(result_files) == 1, result_files
            key = result_files[0].name
            result = json.loads(result_files[0].read_text())
            assert (result['level'], result['moves'], result['owner']) == (1, len(route), '')
            player.click(CONTROLS + 'levels.png')
            player.page('levels')
            player.click('back')
            assert labels <= set(player.page('play')['labels'])
            player.click('Next')
            player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == 2, 'Next did not open Level 2')
            player.click(CONTROLS + 'back.png')
            assert player.target('level-2', player.page('levels'))
        with player.run():
            assert player.target('level-2', open_levels(player))
            assert json.loads((player.game.records / key).read_text()) == result
        for window in (player.game, player.probe):
            (window.records / key).unlink()
        with player.run():
            assert player.target('level-2', open_levels(player))
    print(f'Unpacked result retains all {len(route)} moves, explicit Next, {score}/1000, and unlocked progress')


if __name__ == '__main__':
    main()
