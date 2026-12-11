"""Walk all175 destinations on the actual unpacked player and current probe."""
import collections
import json
import math
from native_player_ui import ROOT, arguments, checkpoint, session, until


def actions(positions, edges):
    neighbors = collections.defaultdict(list)
    for a, b in edges:
        neighbors[a].append(b); neighbors[b].append(a)
    directions = [('left', -1, 0), ('up', 0, -1), ('down', 0, 1), ('right', 1, 0)]
    result = {}
    for node in range(1, 176):
        x, y = positions[node - 1]
        for key, kx, ky in directions:
            best, score = node, 0.0
            for other in neighbors[node]:
                dx = positions[other - 1][0] - x; dy = positions[other - 1][1] - y
                distance = math.hypot(dx, dy)
                candidate = (dx * kx + dy * ky) / distance if distance else 0
                if candidate > score:
                    best, score = other, candidate
            result[node, key] = best
    return result


def path(action, start, target):
    queue = collections.deque([start]); previous = {start: None}
    while queue and target not in previous:
        current = queue.popleft()
        for key in ('left', 'up', 'down', 'right'):
            nxt = action[current, key]
            if nxt not in previous:
                previous[nxt] = current, key; queue.append(nxt)
    assert target in previous, ('destination unreachable by directional controls', start, target)
    steps = []
    while target != start:
        before, key = previous[target]; steps.append((key, target)); target = before
    return reversed(steps)


def unlocked_profile(player, frontier=175):
    with player.run():
        player.select_classic(1)
        player.dismiss_guide()
        player.move()
        data = player.record('local.campaign')
        checkpoint(data)
    assert data.startswith(b'C6')
    # Preserve the actual current board and fingerprint; only test progress is
    # advanced, exactly as the original native all-destinations fixture did.
    data = data[:2] + f'{frontier:04x}'.encode() + b'0' * 1000 + data[1006:]
    player.seed(**{'local.campaign': data})


def private_rooms(player, **discoveries):
    # Private boards stay in temporary profiles; distributable archives remain public.
    source = ROOT / 'levels/secret.json'
    assert source.is_file(), 'This private discovery test requires the real private secret boards'
    for window in (player.probe, player.game):
        (window.records / 'levels').mkdir(parents=True, exist_ok=True)
    player.seed(**{'levels/secret.json': source.read_bytes(), **discoveries})


def wheel(player, vertical, count=1):
    from native_player_ui import xdo
    import time
    button = 4 if vertical > 0 else 5
    for window in (player.probe, player.game):
        bounds = player.frame()
        x, y = bounds['w'] // 2, bounds['h'] // 3
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        if window is player.probe:
            player.wait(lambda f: (f['mouse']['x'], f['mouse']['y']) == (x, y), 'Wheel pointer was not observed')
        else:
            time.sleep(.10)
        xdo('click', '--repeat', count, '--delay', 8, button)
        time.sleep(.10)


def main():
    from world_map_journey_ui_test import map_open
    args = arguments().parse_args()
    geometry = json.loads((ROOT / 'assets/shovey/world-map/scenes.json').read_text())
    edges = geometry['graph']['edges']
    assert len(edges) == 176
    with session(args) as player:
        unlocked_profile(player)
        for width, height, orientation in ((390, 844, 'portrait'), (960, 600, 'landscape')):
            action = actions(geometry['nodes'][orientation], edges)
            with player.run():
                player.size(width, height)
                map_open(player)
                player.key('Home')
                player.wait(lambda f: f['mapLevel'] == 1, 'Home did not reveal level1')
                current, seen = 1, {1}
                for target in range(2, 176):
                    for key, expected in path(action, current, target):
                        player.key(key.title())
                        frame = player.wait(lambda f: f['mapLevel'] == expected, f'{orientation}: {key} {current} -> {expected}')
                        marker = next((t for t in frame['targets'] if t['id'] == f'map-level-{expected}'), None)
                        # The original native tree reported raw circle size and
                        # treated partial intersection as visible (level144 clips
                        # 3.4px at the portrait art boundary).
                        assert marker and marker['rawW'] == marker['rawH'] == 56, (orientation, expected, marker)
                        assert marker['w'] > 0 and marker['h'] > 0, (orientation, expected, marker)
                        assert marker['rawY'] >= -.01 and marker['rawY'] + 56 <= height - 112 + .01, marker
                        current = expected
                    seen.add(current)
                assert seen == set(range(1, 176)), (orientation, len(seen))
                # Exercise the product at the far end; its own saved board
                # proves the identical input reached the unpacked executable.
                player.key('Return')
                player.wait(lambda f: f['page'] == 'play' and f['level'] == 175, 'Final map selection did not play')
                until(lambda: player.record('local.campaign') and checkpoint(player.record('local.campaign'))[2][2:4] == b'af', 'Actual unpacked player did not save level175')
    print('Native map journey local test passed: all175 destinations, actual graph directions, both orientations, 56px controls and product level175 checkpoint')


if __name__ == '__main__':
    main()
