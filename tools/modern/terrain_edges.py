#!/usr/bin/env python3
"""Pack modular moss transitions without repacking the shared sprite atlas."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from wall_tiles import WALL_MASKS


def pack(description):
    folder = ROOT / 'assets/shovey/sprites'
    master = Image.open(Path(__file__).parent / 'source/moss-overlay.png').convert('RGBA')
    # Match opposite edge samples so adjoining overlays form a continuous field.
    pixels = np.asarray(master.resize((64, 64), Image.Resampling.LANCZOS)).astype(float)
    for axis in (0, 1):
        pixels = np.swapaxes(pixels, 0, axis)
        for edge in range(4):
            average = (pixels[edge].copy() + pixels[-1-edge].copy()) / 2
            blend = (1-edge/4)**2
            pixels[edge] = pixels[edge]*(1-blend) + average*blend
            pixels[-1-edge] = pixels[-1-edge]*(1-blend) + average*blend
        pixels = np.swapaxes(pixels, 0, axis)
    y, x = np.mgrid[:64, :64]
    images = []
    for mask in WALL_MASKS:
        alpha = np.ones((64, 64))
        for bit, distance in ((1, x), (2, y), (4, 63-x), (8, 63-y)):
            if not mask & bit:
                t = np.clip(distance / 15, 0, 1)
                alpha *= t*t*(3-2*t)
        for bit, cx, cy in ((16, 0, 0), (32, 63, 0), (64, 63, 63), (128, 0, 63)):
            if mask & bit:
                t = np.clip(np.hypot(x-cx, y-cy) / 19, 0, 1)
                alpha *= t*t*(3-2*t)
        cut = pixels.copy()
        cut[..., 3] *= alpha
        sprite = Image.fromarray(np.rint(cut).astype('uint8'))
        name = f'moss-edge-{mask}'
        # Masks already use display directions in both renderers, just like
        # the masonry beneath them. Do not rotate an edge a second time.
        for orientation, image in (('portrait', sprite), ('landscape', sprite)):
            images.append((orientation+'/'+name, image))
            target = ROOT / ('assets/shovey/sprites' if orientation == 'portrait' else 'assets/shovey-landscape/sprites')
            image.resize((128, 128), Image.Resampling.LANCZOS).save(target / (name+'.png'), optimize=True)
    pitch, columns = 66, 8
    atlas = Image.new('RGBA', (columns*pitch, ((len(images)+columns-1)//columns)*pitch))
    frames = {}
    for index, (name, sprite) in enumerate(images):
        xx, yy = index % columns*pitch+1, index//columns*pitch+1
        atlas.paste(sprite, (xx, yy))
        for box, pos in (((0, 0, 64, 1), (xx, yy-1)), ((0, 63, 64, 64), (xx, yy+64)),
                         ((0, 0, 1, 64), (xx-1, yy)), ((63, 0, 64, 64), (xx+64, yy))):
            atlas.paste(sprite.crop(box), pos)
        frames[name] = [xx, yy, 64, 64]
    atlas.save(folder/'terrain-edges.png', optimize=True)
    page = {'image': 'terrain-edges.png', 'size': list(atlas.size), 'frames': frames}
    description['pages'] = [p for p in description.get('pages', []) if p['image'] != page['image']] + [page]
    return description


def describe():
    for name in ('shovey', 'shovey-landscape'):
        path = ROOT / 'assets' / name / 'art.json'
        description = json.loads(path.read_text())
        additions = [f'sprites/moss-edge-{mask}.png' for mask in WALL_MASKS]
        if name == 'shovey':
            additions.append('sprites/terrain-edges.png')
        description['files'] = [entry for entry in description['files'] if entry['path'] not in additions]
        for asset in additions:
            description['files'].append({'path': asset, 'depicts': 'AI-generated thin moss overlay with connected edges and concave corners',
                                         'sha256': hashlib.sha256((path.parent/asset).read_bytes()).hexdigest()})
        path.write_text(json.dumps(description, indent=2)+'\n')


if __name__ == '__main__':
    path = ROOT / 'assets/shovey/sprites/atlas.json'
    path.write_text(json.dumps(pack(json.loads(path.read_text())), indent=2)+'\n')
    subprocess.run([sys.executable, ROOT / 'scripts/sprite_frames.py'], check=True)
    describe()
