"""Revisit the hidden chest in the unpacked player using disposable saves."""
import json
from pathlib import Path
import time

from PIL import Image, ImageChops, ImageStat
from native_player_ui import ROOT, arguments, session

CHEST = 'You found a secret chest!'
CHEST_CELL = 124
ARROWS = ('Left', 'Up', 'Right', 'Down')


def atlas_match(player, target, expected):
    left, top = round(target['x']), round(target['y'])
    right, bottom = round(target['x'] + target['w']), round(target['y'] + target['h'])
    cell = player.game.screenshot(full=True).crop((left, top, right, bottom))
    sprites = ROOT / 'assets/shovey/sprites'
    frames = json.loads((sprites / 'atlas.json').read_text())['frames']
    errors = {}
    with Image.open(sprites / 'atlas.png') as atlas:
        for state in ('closed', 'open', 'empty'):
            x, y, w, h = frames['portrait/chest-' + state]
            reference = atlas.crop((x, y, x + w, y + h)).convert('RGBA').resize(cell.size, Image.Resampling.BILINEAR)
            opaque = reference.getchannel('A').point(lambda alpha: 255 if alpha >= 250 else 0)
            difference = ImageChops.difference(cell, reference.convert('RGB'))
            errors[state] = sum(ImageStat.Stat(difference, opaque).mean) / 3
    assert errors[expected] < 30 and all(errors[expected] + 4 < error for state, error in errors.items()
                                        if state != expected), (expected, errors)


def visit(player, route, state):
    title = CHEST if state == '10' else 'Empty chest'
    player.presented()
    player.click('Level 29')
    player.wait(lambda frame: frame['level'] == 29 and frame['page'] == 'play', 'Campaign coast missing')
    player.dismiss_guide()
    player.key('Left')
    player.wait(lambda frame: frame['level'] == 1003, 'Hidden cove never opened')
    time.sleep(.68)
    for count, direction in enumerate(route, 1):
        player.key(ARROWS[int(direction)])
        approached = player.wait(lambda frame: frame['level'] == 1003 and frame['moves'] == count,
                                 f'Cove route failed at move {count}')
        if approached['cell'] == CHEST_CELL:
            break
    else:
        raise AssertionError('Authored cove route never reached the chest')
    if not player.target('Back'):
        player.click(CHEST)
    if state == '10':
        result = player.wait(lambda frame: title in frame['labels'], 'The open chest dialog is missing')
        assert not any('Dew' in label for label in result['labels']), result['labels']
        assert all(target['id'] not in ('Connect account', 'Claim reward') for target in result['targets'])
    else:
        result = player.wait(lambda frame: title in frame['labels'], 'Empty chest dialog missing')
        assert 'You have already claimed this chest’s Dew.' in result['labels']
        assert all(target['id'] != 'Connect account' for target in result['targets'])
    at = player.frame()['cell']
    player.key('Left')
    assert player.frame()['cell'] == at, 'The modal let Shovey move'
    player.click('Back')
    player.wait(lambda frame: title not in frame['labels'], 'Chest window did not close')
    target = player.target(CHEST)
    for arrow in ARROWS:
        player.key(arrow)
        if player.frame()['cell'] != at:
            break
        time.sleep(.25)
        if player.frame()['cell'] != at:
            break
    player.wait(lambda frame: frame['level'] == 1003 and frame['cell'] != at, 'Could not uncover the chest sprite')
    # The probe can finish moving before the unpacked game displays the chest.
    player.presented()
    atlas_match(player, target, 'open' if state == '10' else 'empty')
    for _ in range(2):
        player.click(CHEST)
        player.wait(lambda frame: title in frame['labels'], 'The same chest did not reopen')
        player.click('Back')
        player.wait(lambda frame: title not in frame['labels'], 'Chest window did not close')
    player.saved('rewards', ('r1:' + state).encode())
    player.saved('reward.chest.opened', b'1')
    if state == '20':
        player.saved('reward.chest.claimed', b'1')
    else:
        assert not player.record('reward.chest.claimed')
    player.assert_guest()


def main():
    parser = arguments()
    parser.add_argument('--fixture', type=Path, required=True)
    args = parser.parse_args()
    campaign = json.loads((ROOT / 'levels/approved.json').read_text())
    route = next(level['solution'] for level in campaign['hidden_levels'] if level['name'] == '29a')
    assert route == '0300000011022333311221211122'
    for state in ('10', '20'):
        with session(args) as player:
            player.seed(**{'local.campaign': args.fixture.read_bytes(), 'controls': b'off', 'level-updates': b'off'})
            if state == '20':
                player.seed(**{'rewards': b'r1:20'})
            for _ in range(2):
                with player.run():
                    visit(player, route, state)
    print('Unpacked chest: real cove route, open reward and empty claimed artwork, dialog isolation and two reopens across launches passed')


if __name__ == '__main__':
    main()
