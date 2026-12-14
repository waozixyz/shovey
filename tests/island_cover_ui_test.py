"""Check public game navigation and the private Island cover affordances."""
import re
import json

from native_player_ui import CONTROLS, ROOT, arguments, pixels_differ, session

DURATION = re.compile(r'\b(days?|weeks?|months?|years?|hours?|until|ends?|limited|Tag|Tage|Woche|Wochen|Monate?|Stunden?)\b', re.I)


def classic_is_visible(frame):
    return any('/shovey-portrait.jpg' in asset or '/shovey-landscape.jpg' in asset for asset in frame['art'])


def editor(player):
    player.click('Open')
    player.page('editor')
    assert 'New level' in player.frame()['labels']
    player.click('Levels')
    frame = player.wait(lambda current: current['page'] == 'editor_levels' and
                        {'Classic', 'Your levels', 'New level'} <= set(current['labels']) and current,
                        'Editor drafts did not finish loading')
    assert not any(re.fullmatch(r'(Level )?\d+', label) for label in frame['labels'])
    player.click('New level')
    player.page('editor')
    player.click('Classic')
    player.wait(lambda frame: frame['page'] == 'editor_edit' and frame['grid'], 'New Classic board missing')
    player.key('Escape')
    player.page('editor')
    player.key('Escape')
    player.page('editor_levels')
    player.key('Escape')
    player.page('editor')
    player.key('Escape')
    player.page('title')


def covers(args, locale, open_label, unlock):
    with session(args, locale=locale) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            classic = player.game.screenshot()
            player.click('next-cover')
            if args.island:
                player.wait(lambda frame: any('/shovey-island-' in asset for asset in frame['art']), 'Island cover not drawn')
                for width, height in ((320, 720), (960, 600)):
                    player.size(width, height)
                    frame = player.wait(lambda frame: player.target(unlock, frame), 'Island price missing')
                    labels = [item for item in frame['text'] if '40' in item['label']]
                    assert len(labels) == 1, labels
                    offer, action = labels[0], player.target(unlock, frame)
                    assert action['y'] - 24 <= offer['y'] < action['y'] < offer['y'] + offer['h']
                    assert action['x'] <= offer['x'] and offer['x'] + offer['w'] <= action['x'] + action['w']
                    assert not DURATION.search(' '.join(frame['labels']))
                    assert not any('85 Dew' in label or '51 Dew · ' in label for label in frame['labels'])
                player.size(480, 820)
                island = player.changed_picture(classic, 'Island cover did not draw', 5)
                player.click(unlock)
                profile = player.page('profile')
                assert any(node['id'] == 'entity-create-account' for node in profile['profileControls'])
                assert all('purchase' not in target['id'] for target in profile['targets'])
                player.presented()
                opened = player.changed_picture(island, 'Unpacked Island account prompt did not open')
                player.click('Back' if locale == 'en_US.UTF-8' else 'Zurück')
                player.page('title')
                player.presented()
                player.changed_picture(opened, 'Unpacked Island account prompt did not close')
                assert player.target(unlock)
                assert not player.frame()['labels'].count('Level 1')
                player.click('next-cover')
            frame = player.wait(lambda frame: player.target(open_label, frame) and any(
                '/shovey-editor-' in asset for asset in frame['art']), 'Editor cover not drawn')
            assert not any('Dew' in target['id'] for target in frame['targets'])
            editor_cover = player.changed_picture(island if args.island else classic, 'Editor cover did not draw', 5)
            if args.island:
                assert pixels_differ(classic, editor_cover, 5)
            player.click('previous-cover')
            if args.island:
                player.wait(lambda frame: player.target(unlock, frame), 'Previous did not return to Island')
                player.click('previous-cover')
            player.wait(classic_is_visible, 'Previous did not return to Classic')
            assert not list(player.game.records.glob('island*'))
            if locale == 'en_US.UTF-8':
                player.select_classic()
                player.dismiss_guide()
                assert not any(label.startswith('Level 1 / ') for label in player.frame()['labels'])
                player.move()
                player.key('Escape')
                player.page('levels')
                player.key('Escape')
                player.page('title')
                player.click('next-cover')
                if args.island:
                    player.wait(lambda frame: player.target(unlock, frame), 'Island disappeared')
                    player.click('next-cover')
                editor(player)
            player.assert_guest()


ARROWS = ('Left', 'Up', 'Right', 'Down')
ROUTE = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
PAR = 51  # Level 1's verified route length in game/puzzle/level_par.lua
WORDS = {
    'en_US.UTF-8': {'continue': 'Continue', 'header': 'Levels', 'next': 'Next',
                    'complete': 'Level 1 complete', 'score': 'Score'},
    'de_DE.UTF-8': {'continue': 'Fortsetzen', 'header': 'Level', 'next': 'Weiter',
                    'complete': 'Level 1 abgeschlossen', 'score': 'Punkte'},
}


def title(player):
    """The public start is the game itself: one cover, wallet row, no carousel."""
    frame = player.frame()
    assert frame['page'] == 'title'
    cover = 'assets/player/shovey%s.jpg' % ('-portrait' if frame['h'] > frame['w'] else '-landscape')
    assert cover in frame['art']
    assert not any('shovey-island' in art or 'shovey-editor' in art for art in frame['art'])
    assert not any(player.target(action, frame) for action in ('Open', 'next-cover', 'previous-cover'))
    assert not any('Dew' in target['id'] or 'purchase' in target['id'] for target in frame['targets'])
    assert player.target('assets/shovey/shop/stall.png', frame)
    assert player.target('missions', frame) and player.target('profile', frame)
    action, levels = player.target('Level 1', frame), player.target('levels', frame)
    assert action and levels and action['y'] == levels['y'] and action['h'] == levels['h']
    # The removed cover pager left no draggable whitespace: a swipe stays put.
    middle = frame['w'] / 2
    for stop in (middle - 110, middle + 110):
        player.point(middle, 300, (stop, 300))
        player.wait(lambda current: current['page'] == 'title' and player.target('Level 1', current),
                    'A title drag left the game or turned a cover')
    return player.game.screenshot()


def selector(player, unlocked, earned_stars, words):
    frame = player.page('levels')
    assert player.target('back', frame) and player.target('continue', frame)
    assert words['header'] in frame['labels'] and words['continue'] in frame['labels']
    assert player.target('level-%d' % unlocked, frame)
    assert not player.target('level-%d' % (unlocked + 1), frame)
    stars = frame['stars']
    # Every unlocked level card draws its three rating stars.
    assert len(stars) == unlocked * 3, stars
    assert len([star for star in stars if star['earned']]) == earned_stars * 3
    return frame


def result(player, words):
    score = 1000 * PAR // max(PAR, len(ROUTE))
    labels = {words['complete'], words['score'], str(score), '/ 1000'}
    frame = player.wait(lambda current: labels <= set(current['labels']), 'Level 1 result missing')
    assert len(frame['stars']) == 3 and all(star['earned'] for star in frame['stars']), frame['stars']
    assert player.target(words['next'], frame)
    assert player.target(CONTROLS + 'levels.png', frame)
    player.presented()
    return frame


def play_route(player):
    wide = player.frame()['grid']['wide']
    for count, direction in enumerate(ROUTE, 1):
        player.key(ARROWS[(int(direction) + (3 if wide else 0)) % 4])
        player.wait(lambda frame: frame['moves'] == count, 'Public route failed at move %d' % count)


def public_covers(args, locale):
    words = WORDS[locale]
    with session(args, locale=locale) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            cover = title(player)
            player.click('levels')
            selector(player, unlocked=1, earned_stars=0, words=words)
            player.key('Escape')
            player.page('title')
            player.click('Level 1')
            player.page('play')
            player.dismiss_guide()
            frame = player.page('play')
            assert frame['grid'] and frame['level'] == 1
            assert len([item for item in frame['targets']
                        if item['id'] == CONTROLS + 'back.png']) == 1
            player.changed_picture(cover, 'Public player did not draw the Classic board')
            play_route(player)
            result(player, words)
            player.click(CONTROLS + 'levels.png')
            selector(player, unlocked=2, earned_stars=1, words=words)
            player.click('back')
            player.page('title')
            player.presented()
            # Even island-carrying artifacts expose no Island entry here; the
            # public flow must never write Island records either.
            island = list(player.game.records.glob('island*'))
            assert not island, island
            player.assert_guest()


def main(*, default_island=False):
    parser = arguments()
    edition = parser.add_mutually_exclusive_group()
    edition.add_argument('--island', action='store_true', help='Use artifacts that carry the actual Island cover')
    edition.add_argument('--public', action='store_true', help='Verify the public covers omit Island')
    args = parser.parse_args()
    args.island = args.island or (default_island and not args.public)
    for locale, open_label, unlock in (('en_US.UTF-8', 'Open', 'Unlock · 51 Dew'),
                                      ('de_DE.UTF-8', 'Öffnen', 'Freischalten · 51 Dew')):
        if args.island:
            covers(args, locale, open_label, unlock)
        else:
            public_covers(args, locale)
    print('Unpacked covers: English and German ' + ('Island and creator Editor checks' if args.island else 'public navigation, earned stars and result-to-title history') + ' passed')


if __name__ == '__main__':
    main()
