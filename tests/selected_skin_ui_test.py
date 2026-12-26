"""Verify that wearable skins update the native cover portrait and open Profile."""
import json

from native_player_ui import CONTROLS, arguments, pixels_differ, session

SHOP = 'assets/shovey/shop/'
RECORD = 'shop.v1.guest'


def portrait(player, skin):
    frame = player.page('title')
    asset = SHOP + f'profile-skin-{skin}-96.png'
    art = next(item for item in frame['artBounds'] if item['path'] == asset)
    picture = player.game.screenshot(full=True)
    x, y, w, h = (round(art[key]) for key in ('x', 'y', 'w', 'h'))
    assert 0 <= x < x + w <= picture.width and 0 <= y < y + h <= picture.height
    return picture.crop((x, y, x + w, y + h))


def main():
    initial = dict(version=1, owner='', selected=1, owned=6, spent=300)
    with session(arguments().parse_args()) as player:
        player.seed(**{RECORD: json.dumps(initial).encode(), 'level-updates': b'off'})
        with player.run():
            ember = portrait(player, 1)
            player.click(SHOP + 'stall.png')
            player.click('Skins')
            shop = player.page('shop')
            frost = next(item for item in shop['text'] if item['label'] == 'Frost')
            wear = next(target for target in shop['targets'] if target['id'] == 'Wear' and
                        target['x'] <= frost['x'] + frost['w'] / 2 <= target['x'] + target['w'] and
                        frost['y'] < target['y'] < frost['y'] + 200)
            player.point(wear['x'] + wear['w'] / 2, wear['y'] + wear['h'] / 2)
            player.wait(lambda frame: json.loads(player.record(RECORD))['selected'] == 2,
                        'Unpacked player did not persist Frost')
            player.click(CONTROLS + 'back.png')
            assert pixels_differ(ember, portrait(player, 2), 5)
            player.click('profile')
            assert not player.target('profile', player.page('profile'))
            player.key('Escape')
            assert player.target('profile', player.page('title'))
    print('Unpacked cover portrait changes from Ember to Frost and still opens Profile')


if __name__ == '__main__':
    main()
