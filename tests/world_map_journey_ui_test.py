"""Verify continuous art, rail joins and secret routes on the native player."""
import json
import math
import time
from functools import cache
from pathlib import Path

import numpy as np

from native_player_ui import ROOT, arguments, checkpoint, pixels_differ, session, until, xdo
from world_map_all_destinations_ui_test import actions, path, private_rooms, unlocked_profile
from world_map_art_test import digest

GEOMETRY = ROOT / 'assets/shovey/world-map/scenes.json'
VIEWPORTS = ((390, 844, 'portrait'), (960, 600, 'landscape'))
SECRETS = ((29, 1003, '21-S'), (175, 1001, '159-S1'), (175, 1002, '159-S2'))
# Native rectangles enclosing the actual boat on the v5 source crops.
BOATS = {'portrait': (36, 875, 159, 146, 101), 'landscape': (34, 540, 193, 217, 200)}


@cache
def geometry_data():
    return json.loads(GEOMETRY.read_text())


def area_covered(rects, width, height):
    rectangles = [(max(0, x), max(0, y), min(width, x + w), min(height, y + h))
                  for x, y, w, h in rects]
    xs = sorted({0, width, *(x for r in rectangles for x in (r[0], r[2]) if 0 <= x <= width)})
    total = 0
    for left, right in zip(xs, xs[1:]):
        spans = sorted((y, end) for x, y, edge, end in rectangles
                       if x <= left and edge >= right and end > y)
        end = 0
        for top, bottom in spans:
            if bottom > end:
                total += (right - left) * (bottom - max(top, end))
                end = bottom
    return total


def painting(frame):
    return {art['path']: art for art in frame['artBounds']
            if '/world-map/' in art['path'] and art['path'].endswith('.webp')}


def markers(frame):
    return {int(hit['id'].removeprefix('map-level-')): hit for hit in frame['targets']
            if hit['visible'] and hit['id'].startswith('map-level-')}


def footer(frame):
    play = next(hit for hit in frame['targets'] if hit['id'] == 'Play')
    return play['y'] - 43


def rendered(player, description):
    # The probe reports from draw(), just before its buffer is presented.
    time.sleep(.12)
    return until(lambda: not pixels_differ(player.probe.screenshot(), player.game.screenshot(), threshold=3),
                 f'Unpacked player did not render {description}')


def press(player, name):
    frame = player.wait(lambda frame: player.target(name, frame), f'Missing {name} control')
    hit = player.target(name, frame)
    x, y = round(hit['x'] + hit['w'] / 2), round(hit['y'] + hit['h'] / 2)
    tap(player, x, y)


def tap(player, x, y):
    for window in (player.probe, player.game):
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        time.sleep(.10)
        xdo('mousedown', 1)
        time.sleep(.10)
        xdo('mouseup', 1)
        time.sleep(.10)


def map_open(player):
    rendered(player, 'the Classic title')
    press(player, 'levels')
    player.page('levels')
    rendered(player, 'the level list')
    press(player, 'world-map')
    player.page('map')
    rendered(player, 'the world map')


def selected(player, level):
    identifier = f'map-level-{level}'
    return player.wait(
        lambda frame: frame['page'] == 'map' and frame['mapLevel'] == level and
        any(hit['id'] == identifier for hit in frame['targets']),
        f'Map did not select visible level {level}')


def reveal(player, action, target):
    current = player.frame()['mapLevel']
    for key, destination in path(action, current, target):
        player.key(key.title())
        selected(player, destination)
    return selected(player, target)


def inspect(frame):
    arts = painting(frame)
    width, height = frame['w'], frame['h']
    camera_height = footer(frame) - 56
    rects = [(art['x'], art['y'] - 56, art['w'], art['h']) for art in arts.values()]
    missing = width * camera_height - area_covered(rects, width, camera_height)
    assert missing <= max(width, height) * 1.1, ('unpainted viewport', width, height, missing, arts)
    controls = markers(frame)
    geometry = geometry_data()
    wide = width >= height
    points = geometry['nodes']['landscape' if wide else 'portrait']
    scale = height / 941 if wide else max(.41, width / 1086)
    edges = {tuple(sorted(edge)) for edge in geometry['graph']['edges']}
    minimum = math.inf
    ordinary = [(level, hit) for level, hit in controls.items() if level <= 175]
    for index, (level, a) in enumerate(ordinary):
        assert a['w'] == a['h'] == 56, a
        for other, b in ordinary[index + 1:]:
            distance = math.hypot(a['x'] - b['x'], a['y'] - b['y'])
            authored = math.dist(points[level - 1], points[other - 1]) * scale
            assert abs(distance - authored) <= .03, (width, level, other, distance, authored)
            # The original portrait minimum separates all circles. In the
            # landscape painting, separate rails can pass closer together.
            if not wide or tuple(sorted((level, other))) in edges:
                assert distance >= 56, ('controls overlap on the same route', width, level, other, distance)
            minimum = min(minimum, distance)
    return arts, controls, minimum


def capture(player, name, output):
    frame = player.page('map')
    inspect(frame)
    rendered(player, name)
    image = player.game.screenshot(full=True)
    assert image.size == (frame['w'], frame['h']), (name, image.size)
    exposed = image.crop((0, 56, image.width, int(footer(frame))))
    flat = np.count_nonzero(np.all(np.asarray(exposed) == (97, 157, 65), axis=2))
    assert flat < exposed.width * exposed.height * .001, ('placeholder fill exposed', name, flat)
    if output is not None:
        image.save(output / (name + '.png'))


def assert_boat(frame, geometry, orientation):
    index, x, y, width, height = BOATS[orientation]
    scene = geometry['scenes'][index][orientation]
    art = painting(frame)[scene['path']]
    sx, sy = art['w'] / scene['size'][0], art['h'] / scene['size'][1]
    boat = (art['x'] + x * sx, art['y'] + y * sy, width * sx, height * sy)
    left, top, w, h = boat
    assert left >= -1 and top >= -1, ('boat start cropped', orientation, boat)
    assert left + w <= frame['w'] + 1 and top + h <= footer(frame) + 1, (
        'boat sail or hull cropped', orientation, boat, footer(frame))
    final = markers(frame)[175]
    assert final['y'] + final['h'] <= footer(frame) + 1, final
    return boat


def check_seams(player, geometry, orientation, action, first_scene, output):
    axis = 0 if orientation == 'landscape' else 1
    position, extent = ('x', 'w') if axis == 0 else ('y', 'h')
    points = geometry['nodes'][orientation]
    scenes = geometry['scenes'][first_scene:]
    seen = set()
    for earlier, later in zip(scenes, scenes[1:]):
        a, b = earlier[orientation], later[orientation]
        ra, rb = a['world_bounds_before_zoom'], b['world_bounds_before_zoom']
        start = max(ra[axis], rb[axis])
        end = min(ra[axis] + ra[axis + 2], rb[axis] + rb[axis + 2])
        assert end > start, (orientation, earlier['index'], later['index'])
        closest = min(range(1, 176), key=lambda n: abs(points[n - 1][axis] - (start + end) / 2))
        frame = reveal(player, action, closest)
        width = frame['w']
        # The landscape camera stops at the endpoint markers. Use a wider
        # viewport for the two seams outside an endpoint-centered 960px view.
        seam_width = width
        if orientation == 'landscape':
            if earlier['index'] == 0:
                seam_width = 1560
            elif later['index'] == len(geometry['scenes']) - 1:
                seam_width = 2400
        if seam_width != width:
            player.size(seam_width, frame['h'])
            frame = selected(player, closest)
        arts = painting(frame)
        assert a['path'] in arts and b['path'] in arts, (orientation, earlier['index'], closest, arts)
        first, second = arts[a['path']], arts[b['path']]
        low = max(first[position], second[position])
        high = min(first[position] + first[extent], second[position] + second[extent])
        assert high > low and high > 0 and low < (frame['w'] if axis == 0 else footer(frame)), (
            'shared band not visible', orientation, earlier['index'], closest, low, high)
        seen.update(arts)
        capture(player, f'join-{orientation}-{earlier["index"]:02}', output)
        if seam_width != width:
            player.size(width, frame['h'])
    return seen


def check_secrets(player, action, output, orientation):
    for anchor, identity, label in SECRETS:
        player.key('Home')
        selected(player, 1)
        reveal(player, action, anchor)
        press(player, f'map-level-{identity}')
        frame = selected(player, identity)
        assert 'Level ' + label in frame['labels'], frame['labels']
        room = markers(frame)[identity]
        assert room['w'] == room['h'] == 56, room
        capture(player, f'{orientation}-secret-{identity}', output)
        before = player.game.screenshot()
        press(player, 'Play')
        player.wait(lambda f: f['page'] == 'play' and f['level'] == identity,
                    f'Play did not open {label}')
        player.changed_picture(before, f'Native player did not open {label}')
        rendered(player, label)
        player.dismiss_guide()
        press(player, 'assets/shovey/controls/back.png')
        player.page('map')
        rendered(player, f'the world map after leaving {label}')


def main():
    parser = arguments()
    parser.epilog = 'Use Xvfb with a 5200×1400 screen so the two wide windows do not overlap.'
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--secrets-only', action='store_true')
    modes.add_argument('--landscape-beach-only', action='store_true')
    modes.add_argument('--large-portrait-only', action='store_true')
    parser.add_argument('--output', type=Path, help='Save captures and result in this directory')
    args = parser.parse_args()
    if args.output:
        args.output.mkdir(parents=True, exist_ok=True)
    geometry = geometry_data()
    edges = geometry['graph']['edges']
    assert len(edges) == 176 and all(len(points) == 175 for points in geometry['nodes'].values())
    viewports = ((600, 1100, 'portrait'),) if args.large_portrait_only else VIEWPORTS
    if args.landscape_beach_only:
        viewports = VIEWPORTS[1:]
    seen = set()
    peak_kib, minimum_gap = 0, math.inf
    boats = {}
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        unlocked_profile(player)
        if args.secrets_only:
            private_rooms(player, **{f'local.secret{key}': b'1' for key in ('29a', '175a', '175b')})
        for width, height, orientation in viewports:
            action = actions(geometry['nodes'][orientation], edges)
            with player.run():
                player.size(width, height)
                map_open(player)
                player.key('Home')
                selected(player, 1)
                if args.secrets_only:
                    check_secrets(player, action, args.output, orientation)
                    continue
                visited = {1}
                first_level = 143 if args.landscape_beach_only else 2
                for target in range(first_level, 176):
                    frame = reveal(player, action, target)
                    visited.add(frame['mapLevel'])
                    arts, _, distance = inspect(frame)
                    seen.update(arts)
                    minimum_gap = min(minimum_gap, distance - 52)
                    if target in ((63,) if orientation == 'portrait' else (18, 19, 24, 28, 63, 64, 71, 73, 143, 175)):
                        capture(player, f'{orientation}-{target}', args.output)
                assert visited == {1, *range(first_level, 176)}, visited
                boats[orientation] = assert_boat(player.frame(), geometry, orientation)
                capture(player, orientation + '-beach-end', args.output)
                first_scene = 13 if args.landscape_beach_only else 0
                seen.update(check_seams(player, geometry, orientation, action, first_scene, args.output))
                expected = {scene[orientation]['path'] for scene in geometry['scenes'][first_scene:]}
                assert expected <= seen, ('missing painted assets', expected - seen)
                player.size(width, height)
                reveal(player, action, 175)
                press(player, 'Play')
                player.wait(lambda f: f['page'] == 'play' and f['level'] == 175, 'Final destination did not open')
                until(lambda: checkpoint(player.record('local.campaign'))[2][2:4] == b'af',
                      'The native product did not save level 175')
                status = Path(f'/proc/{player.game.process.pid}/status').read_text().splitlines()
                peak_kib = max(peak_kib, int(next(line for line in status if line.startswith('VmHWM:')).split()[1]))
    if args.output:
        result = {'viewports': viewports, 'painted_assets_seen': sorted(seen), 'boats': boats,
                  'peak_rss_kib': peak_kib, 'minimum_visual_gap_px': minimum_gap if math.isfinite(minimum_gap) else None,
                  'geometry_sha256': digest(GEOMETRY), 'binary_sha256': digest(args.binary)}
        (args.output / 'result.json').write_text(json.dumps(result, indent=2) + '\n')
    if args.secrets_only:
        print('Native secret routes passed for all three rooms in portrait and landscape')
    else:
        print(f'Native map journey passed for {len(viewports)} viewports with painted coverage, rail joins and boat framing')


if __name__ == '__main__':
    main()
