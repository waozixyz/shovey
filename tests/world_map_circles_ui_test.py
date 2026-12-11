"""Verify actual native map circles, branch names and detached discoveries."""
import json
import math
from native_player_ui import ROOT, arguments, session
from world_map_journey_ui_test import map_open
from world_map_all_destinations_ui_test import actions, path, private_rooms, unlocked_profile


def main():
    args = arguments().parse_args()
    geometry = json.loads((ROOT / 'assets/shovey/world-map/scenes.json').read_text())
    with session(args) as player:
        unlocked_profile(player)
        private_rooms(player, **{'local.secret175a': b'1', 'local.secret175b': b'1'})
        for width, height, orientation in ((390, 844, 'portrait'), (960, 600, 'landscape')):
            action = actions(geometry['nodes'][orientation], geometry['graph']['edges'])
            with player.run():
                player.size(width, height); map_open(player); player.key('Home')
                current = 1
                for target, label in ((19, '19-A1'), (24, '19-B1'), (175, '159')):
                    for key, expected in path(action, current, target):
                        player.key(key.title())
                        player.wait(lambda f: f['mapLevel'] == expected, 'Map graph navigation did not select the expected board')
                        current = expected
                    frame = player.wait(lambda f: 'Level ' + label in f['labels'], 'Authored branch label is missing')
                    nodes = [n for n in frame['targets'] if n['id'].startswith('map-level-') and n['w'] > 0 and n['h'] > 0]
                    bounds = geometry['world_bounds_before_zoom'][orientation]
                    scale = height / bounds[3] if orientation == 'landscape' else max(.41, width / bounds[2])
                    for index, first in enumerate(nodes):
                        assert first['rawW'] == first['rawH'] == 56, first
                        a = int(first['id'].removeprefix('map-level-'))
                        for second in nodes[index + 1:]:
                            b = int(second['id'].removeprefix('map-level-'))
                            if max(a, b) > 175:
                                continue
                            ax, ay = geometry['nodes'][orientation][a - 1]
                            bx, by = geometry['nodes'][orientation][b - 1]
                            expected = math.hypot(ax - bx, ay - by) * scale
                            actual = math.hypot(first['rawX'] - second['rawX'], first['rawY'] - second['rawY'])
                            assert abs(actual - expected) < .03, (orientation, a, b, actual, expected)
                            # Authored portrait circles are disjoint. Landscape
                            # crossings overlap (19/24 are 38.72px apart); the
                            # original pointer handler resolves nearest centres.
                            if orientation == 'portrait':
                                assert actual >= 56, (first, second)
                frame = player.wait(lambda f: player.target('map-level-1001', f) and player.target('map-level-1002', f), 'Both discovered beach rooms must be fully visible')
                room = player.target('map-level-1001', frame)
                sibling = player.target('map-level-1002', frame)
                assert room['w'] == room['h'] == sibling['w'] == sibling['h'] == 56
                assert not any(t['id'] == 'map-level-1003' for t in frame['targets']), 'Undiscovered room exposed'
                player.point(room['x'] + 1, room['y'] + 1)
                assert player.frame()['mapLevel'] == 175, 'Rectangle corner activated a circular target'
                player.point(room['x'] + 28, room['y'] + 28)
                player.wait(lambda f: f['mapLevel'] == 1001 and 'Level 159-S1' in f['labels'], 'Circle centre did not select discovered room')
                picture = player.game.screenshot()
                player.click('Play')
                player.wait(lambda f: f['page'] == 'play' and f['level'] == 1001, 'Play did not open real secret board')
                player.changed_picture(picture, 'Actual unpacked product did not draw the private board')
    print('Map circles local UI test passed: both orientations, authored spacing and56px circles, branch names, circular hit routing and real discovered-room play')


if __name__ == '__main__':
    main()
