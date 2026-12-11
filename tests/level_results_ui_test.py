"""Play an authored route through the unpacked player and inspect its saved result."""
import json
from pathlib import Path
import re
import time

from native_player_ui import CONTROLS, ROOT, arguments, session, until
from shovey_standalone_ui_test import ARROWS, map_open, select_map

SIZES = ((320, 720), (960, 600))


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
    labels = {'Level 1 complete', '★ ★ ★', f'Score · {score} / 1000', f'Moves · {len(route)}'}
    result = player.wait(lambda frame: labels <= set(frame['labels']), 'Level 1 result missing')
    assert player.target('Next', result)
    assert player.target(CONTROLS + 'levels.png', result)
    time.sleep(2)
    assert labels <= set(player.frame()['labels'])
    return labels


def check_map(player, score, *, rated):
    for width, height in SIZES:
        player.size(width, height)
        frame = player.wait(lambda frame: frame['w'] == width and player.target('map-level-1', frame),
                            'Completed Level 1 is off the map')
        node = player.target('map-level-1', frame)
        x, y = node['rawX'] + node['rawW'] / 2, node['rawY'] + node['rawH'] / 2
        stars = [text for text in frame['text'] if text['label'] == '★' and
                 abs(text['x'] + text['w'] / 2 - x) <= 18 and abs(text['y'] - (y + 24)) < 1]
        assert len(stars) == (3 if rated else 1), stars
        rating = f'Level 1  ·  ★★★ {score}'
        assert (rating in frame['labels']) == rated, frame['labels']
        def bright_stars():
            image = player.game.screenshot(full=True)
            counts = []
            for star in stars:
                x, y = round(star['x']), round(star['y'])
                band = image.crop((x, y, x + round(star['w']), y + round(star['h'])))
                counts.append(sum(count for count, (red, green, blue) in band.getcolors(band.width * band.height)
                                  if red > 220 and green > 180 and blue < 120))
            return counts

        until(lambda: min(bright_stars()) > 6, lambda: f'Unpacked map badge pixels at {width}×{height}: {bright_stars()}')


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
            select_map(player, 1)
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
            player.page('map')
            if player.frame()['mapLevel'] != 1:
                player.click('map-level-1')
                player.wait(lambda frame: frame['mapLevel'] == 1, 'Level 1 could not be selected')
            check_map(player, score, rated=True)
        with player.run():
            map_open(player)
            if player.frame()['mapLevel'] != 1:
                player.click('map-level-1')
                player.wait(lambda frame: frame['mapLevel'] == 1, 'Level 1 could not be selected after reload')
            check_map(player, score, rated=True)
        for window in (player.game, player.probe):
            (window.records / key).unlink()
        with player.run():
            map_open(player)
            if player.frame()['mapLevel'] != 1:
                player.click('map-level-1')
                player.wait(lambda frame: frame['mapLevel'] == 1, 'Legacy Level 1 could not be selected')
            check_map(player, score, rated=False)
            assert not (player.game.records / key).exists()
    print(f'Unpacked result retains all {len(route)} moves, explicit Next, {score}/1000, and durable map badges')


if __name__ == '__main__':
    main()
