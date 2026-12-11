"""Device-local discovery remains reachable after ordinary progress resets."""
from native_player_ui import arguments, session
from world_map_journey_ui_test import map_open, rendered, press
from world_map_all_destinations_ui_test import private_rooms, wheel


def main():
    args = arguments().parse_args()
    for width, height in ((390, 844), (960, 600)):
        with session(args) as player:
            private_rooms(player, **{'local.secret175b': b'1'})
            assert not player.record('local.campaign')
            with player.run():
                player.size(width, height); map_open(player); player.key('Home')
                room = None
                for _ in range(480):
                    room = player.target('map-level-1002')
                    if room:
                        break
                    wheel(player, 1)
                assert room, f'Retained159-S2 is unreachable at frontier1 ({width}x{height})'
                frame = player.frame()
                assert frame['mapLevel'] == 1
                assert not any(t['id'].startswith('map-level-') and 5 <= int(t['id'][10:]) <= 175 for t in frame['targets']), 'A future ordinary board became playable'
                assert not any(t['id'] in ('map-level-1001', 'map-level-1003') for t in frame['targets']), 'Undiscovered sibling exposed'
                rendered(player, 'the retained room at frontier1')
                press(player, 'map-level-1002')
                player.wait(lambda f: f['mapLevel'] == 1002 and 'Level 159-S2' in f['labels'], 'Retained room did not select')
                picture = player.game.screenshot()
                press(player, 'Play')
                player.wait(lambda f: f['page'] == 'play' and f['level'] == 1002, 'Retained room did not open')
                player.changed_picture(picture, 'Actual unpacked product did not draw retained secret')
    print('Retained discovery local UI test passed: frontier1, real159-S2 reachable and playable, ordinary5+ locked, undiscovered siblings hidden, both sizes')


if __name__ == '__main__':
    main()
