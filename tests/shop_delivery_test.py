#!/usr/bin/env python3
"""Verify the exact shop and account portrait assets shipped by the player."""
from pathlib import Path
import json
import sys
import tempfile

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from player_assets import stage


def check(assets):
    stage(assets)
    source = ROOT / 'assets/shovey/shop'
    staging = assets / 'assets/shovey/shop'
    shipped = sorted(file.name for file in staging.glob('*.png'))
    assert shipped == sorted(file.name for file in source.glob('*.png'))
    for name in ('stall', 'chest-closed', 'chest-open', 'book', 'profile-96', 'trophy', 'coins', 'dew'):
        original = source / (name + '.png')
        assert original.read_bytes() == (staging / original.name).read_bytes(), original
    expected_portraits = [ROOT / 'assets/shovey/shop' / 'profile-96.png'] + \
        [ROOT / 'assets/shovey/shop' / f'profile-skin-{skin}-96.png' for skin in range(1, 10)]
    staged_portraits = sorted(path.name for path in staging.glob('profile*-96.png'))
    expected_portrait_names = sorted(original.name for original in expected_portraits)
    assert staged_portraits == expected_portrait_names, (staged_portraits, expected_portrait_names)
    for original in expected_portraits:
        staged = staging / original.name
        assert staged.is_file(), original
        assert original.read_bytes() == staged.read_bytes(), original
        with Image.open(original) as picture:
            assert picture.mode == 'RGBA' and picture.size == (96, 96), original
            alpha = picture.getchannel('A').tobytes()
            pixels = np.asarray(picture)
            if original.name == 'profile-96.png':
                default_alpha = alpha
                default_pixels = pixels
                with Image.open(ROOT / 'assets/shovey/shop/profile.png') as full_size:
                    resized = full_size.resize((96, 96), Image.Resampling.LANCZOS).convert('RGBA')
                    assert np.array_equal(np.asarray(resized), pixels), original
            elif original.name in ('profile-skin-8-96.png', 'profile-skin-9-96.png'):
                assert picture.getbbox() and pixels[:, :, 3].min() == 0, original
                assert np.count_nonzero(pixels[:, :, 3] > 128) > 2000, original
                assert not np.array_equal(default_pixels, pixels), original
            else:
                assert alpha == default_alpha, original
                assert np.array_equal(default_pixels[:, :, 3], pixels[:, :, 3]), original
                height, width, _ = pixels.shape
                ys, xs = np.ogrid[:height, :width]
                radius2 = (xs - 47.5) ** 2 + (ys - 47.5) ** 2
                base_rgb = default_pixels[:, :, :3].astype(int)
                band = (radius2 > 32.75 ** 2) & (radius2 <= 34.5 ** 2) & \
                    (base_rgb[:, :, 1] > base_rgb[:, :, 0] + 20) & \
                    (base_rgb[:, :, 1] > base_rgb[:, :, 2] + 20)
                ring = (radius2 > 32.75 ** 2) & ~band
                assert band.any()
                assert not np.any(np.all(pixels[:, :, :3][band] == default_pixels[:, :, :3][band], axis=1)), original
                assert np.array_equal(default_pixels[:, :, :3][ring], pixels[:, :, :3][ring]), original
                changed = np.any(default_pixels[:, :, :3] != pixels[:, :, :3], axis=2)
                assert changed.any() and not np.any(changed & ring), original

    sprites = ROOT / 'assets/shovey/sprites'
    description = json.loads((sprites / 'atlas.json').read_text())
    for page in description['pages']:
        assert (sprites / page['image']).read_bytes() == (assets / 'assets/shovey/sprites' / page['image']).read_bytes()
    for skin in (8, 9):
        name = f'skin-{skin}-player-down.png'
        assert (sprites / name).read_bytes() == (assets / 'assets/shovey/sprites' / name).read_bytes()


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='shovey-shop-delivery-') as temporary:
        check(Path(temporary))
    print('Shop delivery: exact staged icons, ten portraits and login skin atlas passed')
