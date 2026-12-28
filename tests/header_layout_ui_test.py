"""Check title and play controls, guides, wallet and overlays in private windows."""
import re
import struct
import time

from loading_recovery_ui_test import BACK, HINT, close_hint, hint_count, open_hint
from native_player_ui import CONTROLS, SETTINGS, arguments, session
from shovey_standalone_ui_test import select_level

SHOP = 'assets/shovey/shop/'
BOOK = SHOP + 'book.png'
RESTART = CONTROLS + 'restart.png'
SIZES = ((320, 640), (480, 820), (960, 600))


def separate(first, second):
    return (first['x'] + first['w'] <= second['x'] or second['x'] + second['w'] <= first['x'] or
            first['y'] + first['h'] <= second['y'] or second['y'] + second['h'] <= first['y'])


def one(items, condition):
    return next(item for item in items if condition(item))


def cover(player, width, *, coins='20'):
    frame = player.wait(lambda frame: frame['page'] == 'title' and coins in frame['labels'] and
                        any(path.endswith('player/shovey-logo.png')
                            for path in frame['art']), 'Cover and guest balance did not draw')
    stalls = player.target(SHOP + 'stall.png', frame), player.target('missions', frame)
    market, chest = stalls
    assert market['x'] == chest['x'] and market['y'] + market['h'] <= chest['y']
    book, profile = player.target(BOOK, frame), player.target('profile', frame)
    assert profile['x'] == book['x'] == 12 and profile['y'] + profile['h'] <= book['y']
    assert market['x'] + market['w'] == width - 12
    balance = one(frame['text'], lambda item: item['label'] == coins)
    assert balance['x'] + balance['w'] <= market['x'] and all(separate(balance, item) for item in (book, profile))
    assert not any('leader' in item['id'].lower() for item in frame['targets'])
    path = 'assets/player/shovey-logo.png'
    logo = one(frame['artBounds'], lambda item: item['path'] == path)
    assert logo['y'] >= 8 and logo['w'] <= width * .75 + 1
    assert abs(logo['x'] + logo['w'] / 2 - width / 2) <= 1
    assert all(separate(logo, item) for item in stalls)
    dew = one(frame['artBounds'], lambda item: item['path'] == SHOP + 'dew.png')
    assert dew['x'] + dew['w'] <= market['x'] and separate(dew, balance)
    assert not any(player.target(action, frame) for action in ('Open', 'next-cover', 'previous-cover'))
    levels = player.target('levels', frame)
    action = one(frame['targets'], lambda item: item['id'] == 'Play' or re.fullmatch(r'Level \d+', item['id']))
    assert action['y'] == levels['y'] and action['h'] == levels['h'] == 64
    assert levels['x'] + levels['w'] + 8 == action['x']


def toolbar(player, width):
    frame = player.page('play')
    buttons = [player.target(item, frame) for item in (BACK, RESTART, HINT, SETTINGS)]
    assert all(button and button['w'] == button['h'] == 44 and
               button['y'] == buttons[0]['y'] and 0 <= button['x'] <= width - 44 for button in buttons)
    for path in (BACK, BOOK, RESTART, HINT, SETTINGS):
        button = player.target(path, frame)
        icon = one(frame['artBounds'], lambda item: item['path'] == path)
        assert 36 <= icon['w'] == icon['h'] <= button['w']
        assert button['x'] <= icon['x'] <= button['x'] + button['w'] - icon['w']
        assert 0 <= icon['y'] and icon['y'] + icon['h'] <= 49
    assert buttons[-1]['x'] == width - 52
    assert all(separate(player.target(BOOK, frame), button) for button in buttons)
    assert not any('sound' in child['id'] or '/chest-' in child['id'] or '/stall' in child['id']
                   for child in frame['targets'])
    assert not any(label.startswith('Level 1 /') for label in frame['labels'])


def check_overlays(player, width, height):
    hint_count(player, 3)
    advice = open_hint(player)
    assert 'Next moves:' in advice and 'Next target' in advice
    frame = player.page('hints')
    assert frame['grid'] and not {'Shop', 'Reveal'}.intersection(frame['labels'])
    before = player.record('local.campaign')
    player.key('Left')
    time.sleep(.25)
    assert player.frame()['cell'] == frame['cell'] and player.record('local.campaign') == before
    close_hint(player)
    hint_count(player, 2)
    player.click(RESTART)
    player.page('play')
    assert open_hint(player) == advice
    close_hint(player)
    hint_count(player, 2)
    if width == 320:
        player.size(960, 360)
        player.click(SETTINGS)
        frame = player.page('settings')
        assert 'Touch controls' in frame['labels'] and frame['grid']
        player.click('close-settings')
        player.page('play')
        player.size(width, height)
    if width == 480:
        player.click(SETTINGS)
        player.page('settings')
        player.click('Guide')
        guide = player.page('guide')
        assert 'This level' in guide['labels'] and 'Clear the tasks, then go home.' in guide['labels']
        ball = 'Push the ball into its hole, then go home.'
        assert ball not in guide['labels']
        player.click('All mechanics')
        player.wait(lambda frame: ball in frame['labels'], 'Full guide omitted the ball mechanic')
        player.key('Escape')
        player.page('play')
    player.click(BOOK)
    frame = player.page('collectibles')
    assert {'Journal', '?'}.issubset(frame['labels']) and not {'Still hidden', 'Level 15'}.intersection(frame['labels'])
    player.click(BACK)
    player.page('play')


def main():
    args = arguments().parse_args()
    for width, height in SIZES:
        with session(args) as player:
            today = int(time.time()) // 86400
            plan = struct.pack('<BHIBI', 1, 1, today - 1, 1, 20)
            player.seed(**{'level-updates': b'off', 'earned.shovey.daily-chest.guest.v1': b'c1:' + plan.hex().encode()})
            with player.run():
                player.size(width, height)
                cover(player, width)
                select_level(player, 1)
                frame = player.page('play')
                assert frame['grid']
                if player.target('Swipe and tap', frame):
                    player.click('Swipe and tap')
                player.wait(lambda frame: 'Clear the tasks, then go home.' in frame['labels'], 'First board guide missing')
                player.dismiss_guide()
                player.presented()
                toolbar(player, width)
                player.audio()
                check_overlays(player, width, height)
                player.click(BACK)
                levels = player.page('levels')
                assert player.target('level-1', levels)
                player.click('back')
                player.page('title')
                cover(player, width)
                player.click(SHOP + 'stall.png')
                player.page('shop')
                player.click(BACK)
                cover(player, width)
                player.click('missions')
                chest = player.page('rewards')
                assert {f'Day {day}' for day in range(1, 8)}.issubset(chest['labels'])
                assert {'Missions', 'Log-in', 'Meadow', '25'}.issubset(chest['labels'])
                assert chest['art'].count(HINT) == 4 and chest['art'].count(SHOP + 'coins.png') == 8
                assert chest['art'].count(SHOP + 'chest-closed.png') + chest['art'].count(SHOP + 'chest-open.png') == 7
                player.click('Claim')
                claimed = player.wait(lambda frame: 'Claimed' in frame['labels'] and '45' in frame['labels'],
                                      'Log-in mission did not award 25 coins')
                assert not player.target('Claim', claimed)
                assert any(re.fullmatch(r'Resets in \d{2}:\d{2}:\d{2}', label) for label in claimed['labels'])
                player.click(BACK)
                cover(player, width, coins='45')
                player.click('profile')
                player.page('profile')
                player.click('Back')
                cover(player, width, coins='45')
                player.game.alive()
    print('Unpacked 320/480/960px headers, compact guides, hints, sound, rewards, wallet and Profile passed')


if __name__ == '__main__':
    main()
