"""Open the unpacked player's Journal on private Xvfb."""
from PIL import ImageStat

from native_player_ui import CONTROLS, arguments, session

BOOK = 'assets/shovey/shop/book.png'
RECORD = 'collectibles.v1.guest'
FOUND = b'1' + b'0' * 63


def inspect_book(player):
    cover = player.game.screenshot(full=True)
    icon = next(art for art in player.page('title')['artBounds'] if art['path'] == BOOK)
    x, y, w, h = (round(icon[key]) for key in ('x', 'y', 'w', 'h'))
    assert max(ImageStat.Stat(cover.crop((x, y, x + w, y + h))).stddev) > 8
    player.click(BOOK)
    book = player.page('collectibles')
    assert {'Journal', '1 / 16'} <= set(book['labels']) and book['labels'].count('?') == 15
    assert {'Lucky pebble', 'Rusty key', 'Level 15'}.isdisjoint(book['labels'])
    assert [path for path in book['art'] if '/collectibles/' in path] == ['assets/shovey/collectibles/lucky-pebble.png']
    tile = player.target('journal-lucky-pebble', book)
    assert tile['w'] == tile['h'] >= 44 and not player.target('journal-rusty-key', book)
    player.click('journal-lucky-pebble')
    player.wait(lambda frame: {'Lucky pebble', 'A little luck for the road.'} <= set(frame['labels']),
                'Selecting a discovery did not show its name and description')
    player.changed_picture(cover.resize((144, 144)), 'Unpacked player did not draw the book')
    player.saved(RECORD, FOUND)


def main():
    with session(arguments().parse_args()) as player:
        player.seed(**{RECORD: FOUND, 'level-updates': b'off'})
        with player.run():
            inspect_book(player)
            player.click(CONTROLS + 'back.png')
            assert player.target(BOOK, player.page('title'))
        with player.run():
            inspect_book(player)
    print('Journal shows discoveries, details and question marks across restart')


if __name__ == '__main__':
    main()
