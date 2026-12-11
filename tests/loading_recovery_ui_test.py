"""Open, retry and reload Classic hints through the unpacked Lua player."""
import json

from native_player_ui import CONTROLS, arguments, session

HINT = CONTROLS + 'hint.png'
BACK = CONTROLS + 'back.png'
WALLET = 'shop.v1.guest'


def hint_count(player, expected):
    def shown(frame):
        icon = player.target(HINT, frame)
        return icon and any(item['label'] == str(expected) and
                            icon['x'] <= item['x'] < icon['x'] + icon['w'] and
                            icon['y'] <= item['y'] < icon['y'] + icon['h']
                            for item in frame['text'])
    player.wait(shown, f'Expected {expected} hints on the play header')


def open_hint(player):
    before = player.game.screenshot()
    player.click(HINT)
    frame = player.wait(lambda frame: frame['page'] == 'hints' and
                        any('Try next' in label or 'Next moves' in label for label in frame['labels']),
                        'Authored hint did not finish')
    player.changed_picture(before, 'Unpacked hint panel never rendered')
    return next(label for label in frame['labels'] if 'Next moves' in label)


def close_hint(player):
    modal = player.game.screenshot()
    player.click(BACK)
    player.page('play')
    player.changed_picture(modal, 'Unpacked hint panel did not close')


def main():
    args = arguments().parse_args()
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        for used in (1, 2):
            with player.run():
                player.select_classic()
                player.dismiss_guide()
                hint_count(player, 4 - used)
                labels = open_hint(player)
                data = player.probe.records.joinpath(WALLET).read_bytes()
                wallet = json.loads(data)
                assert wallet['owner'] == '' and wallet['hint_used'] == 0
                assert wallet['hint_free'][1] == str(used) and wallet['hint_free'].count(str(used)) == 1
                player.saved(WALLET, data)
                close_hint(player)
                hint_count(player, 3 - used)
                assert open_hint(player) == labels
                close_hint(player)
                hint_count(player, 3 - used)
                player.saved(WALLET, data)
                if used == 2:
                    player.move()
                player.click(CONTROLS + 'restart.png')
                player.wait(lambda frame: frame['moves'] == 0, 'Restart did not reset the board')
                player.assert_guest()
    print('Unpacked hints retain retry, input and allowance across process restart')


if __name__ == '__main__':
    main()
