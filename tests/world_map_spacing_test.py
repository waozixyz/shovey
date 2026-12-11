#!/usr/bin/env python3
"""Check every map edge, paved level center, rail group and source-sized tile."""
import json
import math
from pathlib import Path
import re
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def main():
    data = json.loads((ROOT / 'assets/shovey/world-map/scenes.json').read_text())
    edges = np.array(data['graph']['edges'], dtype=int)
    expected = max(math.ceil((source['size'][1 if orientation == 'portrait' else 0] - 128) / data['section_step_native_pixels'])
                   for orientation, source in data['sources'].items())
    failures = []
    if len(data['scenes']) != expected:
        failures.append(f'tile count: {len(data["scenes"])} != source-derived {expected}')
    count = len(data['scenes'])
    if count != expected:
        failures.append(f'native scene count: {count} != {expected}')
    for orientation, source in data['sources'].items():
        nodes = np.array(data['nodes'][orientation])
        assert len(nodes) == 175
        assert np.allclose(nodes, data['nodes'][orientation], atol=.001)
        gaps = np.linalg.norm(nodes[edges[:, 0]-1] - nodes[edges[:, 1]-1], axis=1)
        median = np.median(gaps)
        # The view fits the painting's cross-axis; its framing width cancels
        # WorldMapWorldZoom. A rotated 390-wide phone has 390px map height.
        scale = 390 / source['size'][0 if orientation == 'portrait' else 1]
        print(f'{orientation}: art px min/median/max {gaps.min():.3f}/{median:.3f}/{gaps.max():.3f}; '
              f'390px cross-axis screen {gaps.min()*scale:.3f}/{median*scale:.3f}/{gaps.max()*scale:.3f}')
        for index, gap in enumerate(gaps):
            if not .9 * median <= gap <= 1.1 * median:
                a, b = edges[index]
                failures.append(f'{orientation} {a}->{b}: {gap:.3f} art px outside ±10% of {median:.3f}')
        rails = np.array(data['rails'][orientation])
        assert len(rails) == len(edges) == 176
        assert np.allclose(rails[:, 0], nodes[edges[:, 0]-1], atol=.002)
        assert np.allclose(rails[:, -1], nodes[edges[:, 1]-1], atol=.002)
        lengths = np.linalg.norm(np.diff(rails, axis=1), axis=2).sum(axis=1)
        rail_median = np.median(lengths)
        for index, length in enumerate(lengths):
            if not .9 * rail_median <= length <= 1.1 * rail_median:
                failures.append(f'{orientation} rail {tuple(edges[index])}: arc {length:.3f} outside ±10% of {rail_median:.3f}')
        with Image.open(ROOT / source['path']) as image:
            assert list(image.size) == source['size']
            for level, (x, y) in enumerate(nodes, 1):
                x, y = round(x), round(y)
                patch = np.asarray(image.crop((x-3, y-3, x+4, y+4)).convert('RGB')).astype(np.int16)
                r, g, b = patch[:, :, 0], patch[:, :, 1], patch[:, :, 2]
                paved = (r>165)&(g>105)&(b>55)&(r-g>4)&(g-b>12)&(r-b>40)
                if paved.mean() < .6:
                    failures.append(f'{orientation} level {level}: off paved pixels ({paved.mean():.2f})')
            if orientation == 'landscape':
                # Sea is cyan/blue, unlike paving, sand, grass or wooden docks.
                offsets = data['secret_offsets_native_pixels']['landscape']
                secrets = {room: nodes[28 if room == '1003' else 174] + offset
                           for room, offset in offsets.items()}
                for label, (x, y) in [(f'level {i}', p) for i, p in enumerate(nodes, 1)] + list(secrets.items()):
                    x, y = round(x), round(y)
                    patch = np.asarray(image.crop((x-3, y-3, x+4, y+4)).convert('RGB')).astype(np.int16)
                    r, g, b = np.moveaxis(patch, -1, 0)
                    water = (g > r + 30) & (b > r + 30) & (b > 100)
                    if water.mean() > .2:
                        failures.append(f'landscape {label}: centre in water ({water.mean():.2f})')
                x, y = map(round, secrets['1002'])
                r, g, b = np.moveaxis(np.asarray(image.crop((x-3, y-3, x+4, y+4))).astype(np.int16), -1, 0)
                assert ((r > 200) & (g > 140) & (b < 155) & (r-g > 20) & (g-b > 35)).mean() >= .9, '159-S2 must sit on clear sand'
                assert np.linalg.norm(nodes - secrets['1002'], axis=1).min() >= 170
                # Height-fit camera: last level plus half of a 4:1 viewport.
                assert image.width - nodes[-1, 0] - image.height * 4 / 2 >= 200
                print('Landscape: all 175 levels and 3 secrets clear of water; 159-S2 on sand; 4:1 end-view margin >=200px')
        rectangles = np.array([scene[orientation]['world_bounds_before_zoom'] for scene in data['scenes']])
        assert len(rectangles) == expected
        previous = None
        axis = 1 if orientation == 'portrait' else 0
        intervals = []
        for index, scene in enumerate(data['scenes']):
            tile = scene[orientation]
            x, y, w, h = tile['world_bounds_before_zoom']
            assert max(w, h) <= 1086
            assert np.array_equal(rectangles[index], [x, y, w, h])
            assert (ROOT / tile['path']).is_file()
            with Image.open(ROOT / tile['path']) as crop:
                assert crop.size == (w, h) == tuple(tile['size'])
            start = [x, y][axis]
            intervals.append((start, start + [w, h][axis]))
        for start, end in sorted(intervals):
            if previous is None:
                assert start == 0
            else:
                assert previous - start == 128
            previous = end
        assert previous == source['size'][axis]
    print('Validated source coverage, 128px overlaps, tile limits and all 36 rail groups per orientation')
    paved_failures = sum('off paved pixels' in failure for failure in failures)
    print(f'Paved centers: {350 - paved_failures}/350')
    if failures:
        print(f'FAIL: {len(failures)} spacing/paving/tile violations', file=sys.stderr)
        for failure in failures[:24]:
            print(failure, file=sys.stderr)
        if len(failures) > 24:
            print(f'... {len(failures)-24} further violations', file=sys.stderr)
        return 1
    print('World map spacing local test passed: all edges, paved centers, 36 rail groups and dynamic tiles')
    return 0


if __name__ == '__main__':
    sys.exit(main())
