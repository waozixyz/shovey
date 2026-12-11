"""Exercise actual native map selection, painting fit, pan and activation."""
import time
from native_player_ui import arguments, checkpoint, pixels_differ, session, until, xdo
from shovey_standalone_ui_test import map_open
from world_map_all_destinations_ui_test import unlocked_profile


def painting(frame):
    panels = [item for item in frame['artBounds'] if '/world-map/continuous-' in item['path'] and item['path'].endswith('.webp')]
    assert panels, 'Actual map painting is missing'
    return panels


def main():
    args = arguments().parse_args()
    with session(args) as player:
        with player.run():
            map_open(player)
            for width, height in ((320, 720), (600, 1000), (960, 600)):
                frame = player.size(width, height)
                player.wait(lambda f: f['page'] == 'map' and player.target('map-level-1', f), 'Selected level1 is not visible')
                for tile in painting(player.frame()):
                    if width < height:
                        expected = max(width, 1086 * .41)
                        assert abs(tile['w'] - expected) <= 1 and width - expected - 1 <= tile['x'] <= 1, tile
                    else:
                        assert -113 <= tile['y'] <= 1 and abs(tile['h'] - height) <= 1, tile
                assert player.game.screenshot(full=True).size == (width, height)
            player.size(320, 720)
            node = player.target('map-level-1')
            before = node['y']
            start = (node['x'] + 28, node['y'] + 28)
            player.point(*start, (start[0] + 30, start[1] + 75))
            frame = player.wait(lambda f: f['mapLevel'] == 1 and player.target('map-level-1', f) and abs(player.target('map-level-1', f)['y'] - before) > 12, 'Drag did not pan the actual map')
            assert frame['page'] == 'map'
            player.key('Up'); player.key('Down'); player.key('Home')
            frame = player.wait(lambda f: f['mapLevel'] == 1 and player.target('map-level-1', f), 'Keyboard did not reveal level1')
            node = player.target('map-level-1', frame)
            assert node['y'] + node['h'] <= 608, node
            player.click('map-level-1')
            assert player.frame()['page'] == 'map', 'Single selection opened the board'
            time.sleep(.45)
            for window in (player.probe, player.game):
                xdo('windowraise', window.window, 'windowfocus', '--sync', window.window, 'mousemove', '--window', window.window, round(node['x'] + 28), round(node['y'] + 28), 'click', '--repeat', 2, '--delay', 120, 1)
            player.wait(lambda f: f['page'] == 'play' and f['level'] == 1, 'Double activation did not open level1')
            player.dismiss_guide()
            until(lambda: not pixels_differ(player.game.screenshot(), player.probe.screenshot(), 4), 'Actual product did not draw the same ready board as the observational probe')
            player.move()
        unlocked_profile(player, 99)
        with player.run():
            map_open(player)
            player.key('Home'); player.key('Up')
            frame = player.wait(lambda f: f['mapLevel'] == 2, 'Up did not select level2')
            assert 'Level 2' in frame['labels']
            player.click('map-level-1')
            player.wait(lambda f: f['mapLevel'] == 1 and f['page'] == 'map', 'Click did not select level1')
            assert not any(t['id'] in ('map-left', 'map-up', 'map-down', 'map-right') for t in player.frame()['targets'])
            player.key('w')
            player.wait(lambda f: f['mapLevel'] == 2, 'W did not navigate like Up')
            player.click('Play')
            player.wait(lambda f: f['page'] == 'play' and f['level'] == 2, 'Play did not open selected level2')
            until(lambda: player.record('local.campaign') and checkpoint(player.record('local.campaign'))[2][2:4] == b'02', 'Actual unpacked product did not open level2')
    print('Map selection local UI test passed: three painting fits, pan, click/double activation, graph arrows/WASD, explicit Play and product checkpoint')


if __name__ == '__main__':
    main()
