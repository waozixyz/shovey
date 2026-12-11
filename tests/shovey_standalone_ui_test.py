"""Exercise the unpacked Linux game's controls, orientation, map and saved resume."""
import json
import re
import time

from native_player_ui import CONTROLS, ROOT, SETTINGS, arguments, checkpoint, session

ARROWS = ('Left', 'Up', 'Right', 'Down')
SIZES = ((960, 600, 5 / 3), (480, 820, 3 / 5))


def geometry(frame, aspect):
    grid = frame['grid']
    assert grid['x'] >= 0 and grid['y'] >= 0
    assert grid['x'] + grid['w'] <= frame['w'] + .02
    assert grid['y'] + grid['h'] <= frame['h'] + .02
    assert abs(grid['w'] / grid['h'] - aspect) < .01, grid
    return grid


def displayed_cell(frame):
    cell = frame['cell']
    if frame['grid']['wide']:
        return cell // 12, 11 - cell % 12
    return cell % 12, cell // 12


def move_pointer(player, frame, pad=False, beside=False):
    grid, screen = frame['grid'], displayed_cell(frame)
    if pad:
        rect = frame['pad']
        x, y, third = rect['x'] + rect['size'] / 2, rect['y'] + rect['size'] / 2, rect['size'] / 3
    else:
        x, y = grid['x'] + grid['w'] / 2, grid['y'] + grid['h'] / 2
        if beside:
            assert grid['x'] > 8
            x = grid['x'] / 2
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        if beside and dx:
            continue
        moves = player.frame()['moves']
        if pad:
            player.point(x + dx * third, y + dy * third)
        else:
            player.point(x, y, (x + dx * 90, y + dy * 90))
        try:
            moved = player.wait(lambda current: current['moves'] > moves, 'Pointer did not move', 1)
        except AssertionError:
            continue
        moved_x, moved_y = displayed_cell(moved)
        assert (moved_x - screen[0], moved_y - screen[1]) == (dx, dy), (screen, moved, dx, dy)
        player.saved_campaign(moved)
        return
    raise AssertionError('No swipe or pad input moved the board')


def map_open(player):
    player.click('levels')
    levels = player.page('levels')
    card = player.target('level-1', levels)
    assert card['w'] >= 48 and card['h'] >= 48
    save = levels['campaign'].encode()
    if not save or (checkpoint(save)[0] <= 1 and b'1' not in checkpoint(save)[1]):
        assert not any(re.fullmatch(r'level-(?!1$)\d+', target['id']) for target in levels['targets'])
    player.click('world-map')
    frame = player.page('map')
    panels = [art for art in frame['artBounds'] if '/world-map/' in art['path'] and art['path'].endswith('.webp')]
    covered_to = 56
    for panel in sorted(panels, key=lambda art: art['y']):
        if panel['y'] <= covered_to + 1:
            covered_to = max(covered_to, panel['y'] + panel['h'])
    assert covered_to >= frame['h'] - 112, panels
    assert {'Levels', 'Play'} <= set(frame['labels'])
    return frame


def select_map(player, level):
    frame = map_open(player)
    if frame['mapLevel'] != level:
        player.click(f'map-level-{level}')
        player.wait(lambda current: current['mapLevel'] == level, f'Map did not select {level}')
    player.click('Play')
    return player.wait(lambda current: current['page'] == 'play' and current['level'] == level, f'Map did not start {level}')


def return_to_title(player):
    player.click(CONTROLS + 'back.png')
    frame = player.wait(lambda current: current['page'] in ('title', 'levels'), 'Classic level did not close')
    if frame['page'] == 'levels':
        player.click('back')
    player.page('title')


def editor(player):
    player.click('next-cover')
    player.wait(lambda frame: player.target('Open', frame), 'Editor cover missing')
    player.click('Open')
    player.page('editor')
    player.click('Levels')
    listing = player.wait(lambda frame: frame['page'] == 'editor_levels' and
                          {'Classic', 'Your levels', 'New level'} <= set(frame['labels']) and frame,
                          'Editor drafts did not finish loading')
    assert not any(re.fullmatch(r'(Level )?\d+', label) for label in listing['labels'])
    player.click('New level')
    player.page('editor')
    player.click('Classic')
    player.page('editor_edit')
    for width, height in ((390, 844), (844, 390), (580, 600), (480, 820)):
        geometry(player.size(width, height), 5 / 3 if width > height else 3 / 5)
    player.click('Play')
    player.page('editor_test')
    for width, height in ((390, 844), (844, 390), (480, 820)):
        frame = player.size(width, height)
        grid = geometry(frame, 5 / 3 if width > height else 3 / 5)
        start = (grid['x'] + grid['w'] / 2, grid['y'] + grid['h'] / 2)
        for dx, dy in ((0, -90), (90, 0), (0, 90), (-90, 0)):
            player.point(*start, (start[0] + dx, start[1] + dy))
            try:
                player.wait(lambda view: view['editorCell'] != frame['editorCell'], 'Editor swipe did not move', 1)
                break
            except AssertionError:
                pass
        else:
            raise AssertionError('Editor play stayed still at every swipe direction')
    for name in ('editor_edit', 'editor', 'editor_levels', 'editor', 'title'):
        player.key('Escape')
        player.page(name)
    player.click('previous-cover')
    player.wait(lambda frame: player.target('Level 1', frame) or player.target('Play', frame), 'Classic cover missing')


def campaign_result(player):
    route = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
    first = player.frame()
    for count, direction in enumerate(route, 1):
        player.key(ARROWS[(int(direction) + (3 if first['grid']['wide'] else 0)) % 4])
        player.wait(lambda frame: frame['moves'] == count, f'Campaign route failed at move {count}')
    result = player.wait(lambda frame: any('1000 / 1000' in label for label in frame['labels']), 'Level 1 result missing')
    assert any('51' in label for label in result['labels'])
    player.click('Next')
    played = player.wait(lambda frame: frame['level'] == 2 and frame['page'] == 'play', 'Next did not open Level 2')
    assert played['cell'] != first['cell'] or played['campaign'] != first['campaign']


def choose_controls(player, label, setting):
    board = player.game.screenshot()
    player.click(SETTINGS)
    player.page('settings')
    player.changed_picture(board, 'The unpacked player did not open Settings')
    player.click(label)
    player.saved('controls', setting)
    player.click('close-settings')
    player.page('play')


def main():
    parser = arguments()
    parser.add_argument('--classic-levels', type=int, default=175)
    options = parser.add_mutually_exclusive_group()
    options.add_argument('--map-only', action='store_true')
    options.add_argument('--map-resume-only', action='store_true')
    args = parser.parse_args()
    with session(args) as player:
        with player.run():
            cover = player.game.screenshot()
            title = player.frame()
            assert title['count'] == args.classic_levels
            assert not any('account progress' in label.lower() or label == 'Arcade' for label in title['labels'])
            if args.map_only or args.map_resume_only:
                select_map(player, 1)
            else:
                player.click('Level 1')
                player.page('play')
            player.dismiss_guide()
            frame = player.page('play')
            assert not player.target('continue', frame)
            assert frame['grid'] and player.target(CONTROLS + 'back.png', frame)
            assert len([target for target in frame['targets'] if target['id'] == CONTROLS + 'back.png']) == 1
            player.changed_picture(cover, 'Unpacked player did not draw the Classic board')
            if args.map_only:
                return_to_title(player)
                player.size(960, 600)
                assert map_open(player)['mapLevel'] == 1
                print('Unpacked Linux player: both orientations retain the map terrain and Level 1 selection')
                return
            if not args.map_resume_only:
                player.audio()
                player.click(SETTINGS)
                player.page('settings')
                player.click('Not now')
                player.saved('level-updates', b'off')
                player.click('close-settings')
                player.page('play')
            player.move()
            if not args.map_resume_only:
                move_pointer(player, player.frame(), beside=True)
                layouts = {}
                for width, height, aspect in SIZES:
                    save = checkpoint(player.record('local.campaign'))
                    state = player.size(width, height)
                    layouts[width] = geometry(state, aspect)
                    assert checkpoint(player.record('local.campaign')) == save
                    move_pointer(player, state)
                choose_controls(player, 'Movement pad', b'on')
                for width, height, aspect in SIZES:
                    frame = player.size(width, height)
                    grid, pad = geometry(frame, aspect), frame['pad']
                    assert all(abs(grid[field] - layouts[width][field]) <= 1 for field in ('x', 'y', 'w', 'h'))
                    assert pad['x'] < width / 3 and height * .7 < pad['y'] + pad['size'] <= height
                    assert pad['x'] < grid['x'] + grid['w'] and pad['x'] + pad['size'] > grid['x']
                    assert pad['y'] < grid['y'] + grid['h'] and pad['y'] + pad['size'] > grid['y']
                    move_pointer(player, frame, pad=True)
                choose_controls(player, 'Swipe and tap', b'off')
                assert not player.page('play')['pad']
                assert all(abs(player.frame()['grid'][field] - layouts[480][field]) <= 1 for field in ('x', 'y', 'w', 'h'))
                return_to_title(player)
                editor(player)
                player.click('Level 1')
                player.page('play')
            saved = checkpoint(player.record('local.campaign'))
            moved = player.frame()
            player.assert_guest()
            return_to_title(player)
        with player.run():
            resumed = select_map(player, 1)
            assert (resumed['cell'], resumed['moves']) == (moved['cell'], moved['moves'])
            assert checkpoint(player.record('local.campaign')) == saved
            player.click(CONTROLS + 'restart.png')
            restarted = player.wait(lambda frame: frame['moves'] == 0, 'Restart left moves in the board')
            player.saved('local.campaign', restarted['campaign'].encode())
            assert checkpoint(restarted['campaign'].encode()) != saved
            player.assert_guest()
            if not args.map_resume_only:
                campaign_result(player)
    print('Unpacked Linux player: Classic controls, viewport and save, map resume and Restart passed')


if __name__ == '__main__':
    main()
