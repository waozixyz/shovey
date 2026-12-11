"""Exercise real map controls and camera framing on the native player."""
import math
from pathlib import Path
import time

from native_player_ui import arguments, checkpoint, session, until, xdo
from world_map_all_destinations_ui_test import actions
from world_map_journey_ui_test import (
    SECRETS, VIEWPORTS, assert_boat, capture, footer, geometry_data, inspect,
    map_open, markers, painting, press, rendered, reveal, selected,
)


def camera(frame):
    return frame['mapX'], frame['mapY']


def center(hit):
    return hit['x'] + hit['w'] / 2, hit['y'] + hit['h'] / 2


def full_hit(hit, frame):
    return (hit['w'] == hit['h'] == 56 and
            0 <= hit['x'] <= frame['w'] - 56 and 0 <= hit['y'] <= footer(frame) - 56)


def wheel(player, x, y, direction, count=1):
    for window in (player.probe, player.game):
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        if window is player.probe:
            player.wait(lambda frame: (frame['mouse']['x'], frame['mouse']['y']) == (x, y),
                        f'Probe did not observe the wheel pointer at {x}, {y}')
        else:
            time.sleep(.10)
        if count == 1:
            xdo('mousedown', direction)
            time.sleep(.06)
            xdo('mouseup', direction)
        else:
            xdo('click', '--repeat', count, '--delay', 8, direction)
        time.sleep(.10)
    return player.page('map')


def drag(player, start, end):
    x, y = map(round, start)
    end_x, end_y = map(round, end)
    for window in (player.probe, player.game):
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        if window is player.probe:
            player.wait(lambda frame: (frame['mouse']['x'], frame['mouse']['y']) == (x, y),
                        f'Probe did not observe the drag start at {x}, {y}')
        else:
            time.sleep(.10)
        xdo('mousedown', 1)
        time.sleep(.10)
        xdo('mousemove', '--window', window.window, end_x, end_y)
        time.sleep(.10)
        xdo('mouseup', 1)
        time.sleep(.10)
    return player.page('map')


def home(player):
    current = player.page('map')
    width, height = current['w'], current['h']
    landscape = width > height
    orientation = 'landscape' if landscape else 'portrait'
    geometry = geometry_data()
    _, _, art_width, art_height = geometry['world_bounds_before_zoom'][orientation]
    x, y = geometry['nodes'][orientation][0]
    scale = height / art_height if landscape else max(.41, width / art_width)
    bottom = footer(current)
    x, y = x * scale - width / 2, y * scale - bottom / 2
    if not landscape:
        x = max(0, min(art_width * scale - width, x))
    y = max(0, min(art_height * scale - bottom, y))
    player.key('Home')
    return player.wait(lambda frame: frame['page'] == 'map' and frame['mapLevel'] == 1 and
                       math.dist(camera(frame), (x, y)) <= 1,
                       'Home did not recenter the map at level 1')


def scale_from_art(frame, geometry, orientation):
    bounds = geometry['world_bounds_before_zoom'][orientation]
    expected = frame['h'] / bounds[3] if orientation == 'landscape' else max(.41, frame['w'] / bounds[2])
    images = {scene[orientation]['path']: scene[orientation]['size'] for scene in geometry['scenes']}
    for path, art in painting(frame).items():
        w, h = images[path]
        assert abs(art['w'] / w - expected) < .01 and abs(art['h'] / h - expected) < .01, (expected, art)
    return expected


def verify_endpoints(player, geometry, orientation, fresh):
    initial = home(player)
    width, height = initial['w'], initial['h']
    assert initial['mapLevel'] == 1
    scale = scale_from_art(initial, geometry, orientation)
    full = geometry['world_bounds_before_zoom'][orientation]
    last = geometry['nodes'][orientation][-1]
    if orientation == 'portrait':
        assert abs(initial['mapY'] + footer(initial) - full[3] * scale) <= 1, camera(initial)
    else:
        start = wheel(player, width // 2, height // 3, 5, 30)
        assert abs(center(markers(start)[1])[0] - width / 2) <= 2, start['mapX']
        assert math.dist(camera(home(player)), camera(initial)) <= 1
    picture = player.game.screenshot()
    end = None
    for _ in range(100):
        frame = wheel(player, width // 2, height // 3, 4, 5)
        assert frame['mapLevel'] == 1, 'Wheel changed selected board'
        if orientation == 'portrait' and frame['mapY'] <= 1:
            end = frame
            break
        if orientation == 'landscape' and abs(last[0] * scale - frame['mapX'] - width / 2) <= 2:
            end = frame
            break
    assert end, ('Could not wheel to the far end', width, height, camera(frame))
    player.changed_picture(picture, 'The native product did not scroll to the endpoint')
    rendered(player, f'the {orientation} endpoint')
    x, y = last[0] * scale - end['mapX'], last[1] * scale - end['mapY']
    assert 26 <= x <= width - 26 and 26 <= y <= footer(end) - 26, (x, y, end['mapLevel'])
    if fresh:
        assert 175 not in markers(end), 'A locked board became playable'
        player.point(x, y)
        assert player.page('map')['mapLevel'] == 1
    assert not set(markers(end)).intersection(identity for _, identity, _ in SECRETS)
    if orientation == 'landscape':
        clamped = wheel(player, width // 2, height // 3, 4, 30)
        assert math.dist(camera(clamped), camera(end)) <= 2, (camera(clamped), camera(end))
        wheel(player, width // 2, height // 3, 5)
        reversed_end = player.wait(lambda frame: frame['mapX'] < clamped['mapX'] - 1,
                                   'Overscroll delayed the first reverse notch', timeout=5)
        assert reversed_end['mapLevel'] == 1
    home(player)


def verify_drag(player, geometry, orientation):
    first = home(player)
    width = first['w']
    action = actions(geometry['nodes'][orientation], geometry['graph']['edges'])
    reveal(player, action, 2)
    first = home(player)
    origin, neighbor = geometry['nodes'][orientation][:2]
    dx, dy = neighbor[0] - origin[0], neighbor[1] - origin[1]
    length = math.hypot(dx, dy)
    assert length > 10
    picture = player.game.screenshot()
    moved = wheel(player, width // 2, 150, 4, 3)
    assert moved['mapLevel'] == 1 and math.dist(camera(first), camera(moved)) > 8
    player.changed_picture(picture, 'Wheel did not change the actual map painting')
    for drag_x, drag_y in ((-dy * 70 / length, dx * 70 / length), (-dx * 120 / length, -dy * 120 / length)):
        origin_frame = home(player)
        point = (width // 2, 180)
        frame = drag(player, point, (point[0] + drag_x, point[1] + drag_y))
        assert frame['mapLevel'] == 1
        for before, after, delta in zip(camera(origin_frame), camera(frame), (drag_x, drag_y)):
            assert min(0, delta) - 3 <= before - after <= max(0, delta) + 3, (before, after, delta)
    assert math.dist(camera(origin_frame), camera(frame)) > 8, (
        'Along-road drag did not move', width, camera(origin_frame), camera(frame), frame['mouse'])
    if orientation == 'landscape':
        initial = home(player)
        point = (width // 2, 180)
        for direction, bound in ((1, 0), (-1, initial['h'] - footer(initial))):
            start_y = 330 if direction < 0 else point[1]
            drag(player, (point[0], start_y), (point[0], start_y + direction * 150))
            frame = player.wait(lambda f: abs(f['mapY'] - bound) <= 1,
                                f'Landscape vertical drag did not reach {bound}')
            assert frame['mapLevel'] == 1 and abs(frame['mapX'] - initial['mapX']) <= 1
            assert abs(next(iter(painting(frame).values()))['y'] + bound) <= 1
            rendered(player, 'landscape vertical drag')
    player.key('End')
    end = player.wait(lambda f: f['mapLevel'] > 1, 'End did not select an available level')
    assert end['mapLevel'] in markers(end)
    home(player)


def verify_double_click(player):
    initial = home(player)
    anchor = (initial['w'] // 2, 175)
    drag(player, anchor, (anchor[0], anchor[1] + 96))
    panned = player.wait(lambda frame: math.dist(camera(frame), camera(initial)) > 55,
                         'Could not pan the first two boards off center')
    hit = markers(panned)[2]
    press(player, 'map-level-2')
    frame = selected(player, 2)
    assert math.dist(camera(frame), camera(panned)) <= 1, (
        'Selecting a panned marker moved it', camera(panned), camera(frame))
    rendered(player, 'the panned selection')
    home(player)
    drag(player, anchor, (anchor[0], anchor[1] + 96))
    player.wait(lambda frame: math.dist(camera(frame), camera(panned)) <= 1,
                'Could not restore the same panned marker')
    x, y = map(round, center(hit))
    for window in (player.probe, player.game):
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        time.sleep(.10)
        xdo('click', '--repeat', 2, '--delay', 120, 1)
    player.wait(lambda f: f['page'] == 'play' and f['level'] == 2,
                'Double click did not open panned level 2')
    until(lambda: checkpoint(player.record('local.campaign'))[2][2:4] == b'02',
          'Double click did not save level 2 on the unpacked player')
    player.dismiss_guide()
    player.key('Escape')
    player.page('map')


def verify_forks(player, geometry, orientation, action, output):
    for entry, left, right, _, _ in geometry['graph']['forks']:
        home(player)
        frame = reveal(player, action, entry)
        for choice in (left, right):
            assert full_hit(markers(frame)[choice], frame), (entry, choice, markers(frame))
        capture(player, f'fork-{orientation}-{entry}', output)
        ends = []
        for x in (20, frame['w'] - 20):
            home(player)
            reveal(player, action, entry)
            press(player, f'map-level-{entry}')
            start = selected(player, entry)
            forward = wheel(player, x, start['h'] // 2, 4)
            ends.append(camera(forward))
            assert forward['mapLevel'] == entry
            capture(player, f'wheel-{orientation}-{entry}-{x}', output)
            reverse = wheel(player, frame['w'] - x, frame['h'] // 2, 5)
            assert reverse['mapLevel'] == entry and math.dist(camera(start), camera(reverse)) <= 2, (
                'Reversal switched arms', orientation, entry, x, camera(start), camera(forward), camera(reverse))
        assert math.dist(*ends) > 8, ('Cursor halves followed the same arm', orientation, entry, ends)


def verify_scale(player, geometry, orientation, action, output, whole_journey):
    points = geometry['nodes'][orientation]
    targets = range(1, 176) if whole_journey else (1, 7, 8, 18, 19, 63, 64, 175)
    for target in targets:
        frame = reveal(player, action, target)
        _, controls, _ = inspect(frame)
        baseline = scale_from_art(frame, geometry, orientation)
        hit = next(hit for hit in frame['targets'] if hit['id'] == f'map-level-{target}')
        assert hit['y'] >= 20 and hit['y'] + hit['h'] <= footer(frame), (orientation, target, hit)
        avatar = next(art for art in frame['artBounds'] if art['path'].endswith('/shovey-avatar.png'))
        assert 0 <= avatar['y'] <= footer(frame) - avatar['h'], (target, avatar)
        if len(controls) > 1:
            a, b = list(controls)[:2]
            observed = math.dist(center(controls[a]), center(controls[b])) / math.dist(points[a - 1], points[b - 1])
            assert abs(observed - baseline) < .01, (orientation, target, observed, baseline)
        if whole_journey:
            for entry, left, right, merge, _ in geometry['graph']['forks']:
                if entry < target < merge:
                    candidates = range(right, merge) if target < right else range(left, right)
                    axis = 0 if orientation == 'landscape' else 1
                    peer = min(candidates, key=lambda level: abs(points[level - 1][axis] - points[target - 1][axis]))
                    assert peer in controls and full_hit(controls[peer], frame), (orientation, target, peer, controls)
        elif target in (8, 64):
            time.sleep(.2)
            settled = selected(player, target)
            press(player, f'map-level-{target}')
            revealed = selected(player, target)
            assert math.dist(camera(settled), camera(revealed)) <= 1, (orientation, target)
        if target in (10, 20, 29, 49, 77, 81, 97, 113, 118, 141, 146, 175):
            capture(player, f'scale-{orientation}-{target}', output)
    if whole_journey:
        start = reveal(player, action, 20)
        for _ in range(180):
            frame = wheel(player, 20, start['h'] // 2, 4)
            assert frame['mapLevel'] == 20, 'Wheel changed the selected destination'
            if {97, 98} <= markers(frame).keys():
                scale_from_art(frame, geometry, orientation)
                capture(player, f'fixed-selection-{orientation}-97', output)
                break
        else:
            raise AssertionError(f'Wheel did not reach levels 97 and 98 in {orientation}')


def main():
    parser = arguments()
    parser.epilog = 'Use Xvfb with a 5200×1400 screen so the two wide windows do not overlap.'
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--forks-only', action='store_true')
    modes.add_argument('--journey', action='store_true')
    modes.add_argument('--zoom-settle', action='store_true')
    parser.add_argument('--frontier', type=int, default=99)
    parser.add_argument('--output', type=Path, help='Save images in this directory')
    args = parser.parse_args()
    if not 2 <= args.frontier <= 175:
        parser.error('--frontier must be between 2 and 175')
    if (args.journey or args.zoom_settle) and args.frontier != 175:
        parser.error('Scale and journey checks require --frontier 175')
    if args.output:
        args.output.mkdir(parents=True, exist_ok=True)
    geometry = geometry_data()
    full = not (args.forks_only or args.journey or args.zoom_settle)
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        with player.run():
            if full:
                map_open(player)
                for width, height, orientation in VIEWPORTS:
                    player.size(width, height)
                    verify_endpoints(player, geometry, orientation, fresh=True)
            else:
                map_open(player)
            home(player)
            press(player, 'Play')
            player.page('play')
            player.dismiss_guide()
            player.move()
            saved = player.record('local.campaign')
            checkpoint(saved)
        assert saved.startswith(b'C6')
        player.seed(**{'local.campaign': b'C6' + f'{args.frontier:04x}'.encode() + b'0' * 1000 + saved[1006:]})
        with player.run():
            map_open(player)
            for width, height, orientation in VIEWPORTS:
                player.size(width, height)
                home(player)
                action = actions(geometry['nodes'][orientation], geometry['graph']['edges'])
                if args.forks_only:
                    verify_forks(player, geometry, orientation, action, args.output)
                elif args.journey or args.zoom_settle:
                    verify_scale(player, geometry, orientation, action, args.output, args.journey)
                else:
                    verify_drag(player, geometry, orientation)
                    verify_endpoints(player, geometry, orientation, fresh=False)
                    if orientation == 'portrait':
                        verify_double_click(player)
            if full and args.frontier == 175:
                for width, height in ((960, 600), (1560, 390), (2400, 600)):
                    player.size(width, height)
                    player.key('End')
                    frame = selected(player, 175)
                    assert_boat(frame, geometry, 'landscape')
                    capture(player, f'sea-end-{width}', args.output)
            home(player)
            press(player, 'Play')
            player.page('play')
            until(lambda: checkpoint(player.record('local.campaign'))[2][2:4] == b'01',
                  'Native game did not reopen level 1')
            player.key('Escape')
            selected(player, 1)
        with player.run():
            map_open(player)
            selected(player, 1)
    print('Native map camera passed keyboard selection, map framing and reopening in both orientations')


if __name__ == '__main__':
    main()
