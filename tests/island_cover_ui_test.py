"""Check the unpacked cover carousel and guest Island purchase affordance."""
import re

from native_player_ui import arguments, pixels_differ, session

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


def main(*, default_island=False):
    parser = arguments()
    edition = parser.add_mutually_exclusive_group()
    edition.add_argument('--island', action='store_true', help='Use artifacts that carry the actual Island cover')
    edition.add_argument('--public', action='store_true', help='Verify the public covers omit Island')
    args = parser.parse_args()
    args.island = args.island or (default_island and not args.public)
    for locale, open_label, unlock in (('en_US.UTF-8', 'Open', 'Unlock · 51 Dew'),
                                      ('de_DE.UTF-8', 'Öffnen', 'Freischalten · 51 Dew')):
        covers(args, locale, open_label, unlock)
    print('Unpacked covers: English and German navigation, Classic save and creator-only Editor passed')


if __name__ == '__main__':
    main()
