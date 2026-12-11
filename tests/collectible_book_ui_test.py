"""Open the unpacked player's Collectibles book on private Xvfb."""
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
    assert {'Collectibles', '1 / 16', 'Lucky pebble', 'A little luck for the road.'} <= set(book['labels'])
    assert {'Still hidden', 'Level 15'}.isdisjoint(book['labels'])
    assert len([path for path in book['art'] if '/collectibles/' in path]) > 1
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
    print('Unpacked Collectibles shows found art, name, flavour and hidden silhouettes across restart')


if __name__ == '__main__':
    main()
