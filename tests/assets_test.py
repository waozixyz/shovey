#!/usr/bin/env python3
"""Every picture the game draws and every sound it plays exists, has the
expected size or format, and is listed in its folder's art.json or
sounds.json with a matching checksum."""
import hashlib
import json
from pathlib import Path
import re
import wave
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from wall_tiles import WALL_KINDS, WALL_MASKS

expected_locales = {'cs', 'de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'ko', 'pt', 'ru', 'zh'}
laser_locale_keys = {
    'shovey_piece_mirror_ne', 'shovey_piece_mirror_nw',
    'shovey_piece_laser_left', 'shovey_piece_laser_up',
    'shovey_piece_laser_right', 'shovey_piece_laser_down',
    'shovey_piece_laser_receiver', 'shovey_level',
    'shovey_piece_bees', 'shovey_piece_hive', 'shovey_tip_bees',
    'shovey_piece_shooter_left', 'shovey_piece_shooter_up',
    'shovey_piece_shooter_right', 'shovey_piece_shooter_down',
    'shovey_tip_shooters',
}
locale_paths = sorted((ROOT / 'src/locales').glob('*.txt'))
assert {path.stem for path in locale_paths} == expected_locales
for path in locale_paths:
    entries = {}
    for section in re.split(r'(?m)^---\n', path.read_text()):
        if not section.strip():
            continue
        lines = section.splitlines()
        heading = next((line for line in lines if line), '')
        key = re.fullmatch(r'\[(shovey_[^\]]+)\]', heading)
        assert key, f'{path.name}: invalid locale heading {heading!r}'
        value = '\n'.join(lines[lines.index(heading) + 1:]).rstrip()
        assert not re.search(r'^\[shovey_[^\]]+\]$', value, re.MULTILINE), \
            f'{path.name}: {key.group(1)} contains another locale heading'
        entries[key.group(1)] = value
    assert laser_locale_keys <= entries.keys(), f'{path.name}: missing {sorted(laser_locale_keys - entries.keys())}'

classic = [f'tile-{kind}' for kind in (*range(41), *range(44, 79), *range(82, 143), *range(148, 167), *range(169, 173))]
classic += ['gate-open', 'gate-open-0', 'gate-open-1', 'gate-open-2'] + [f'abyss-edge-{mask}' for mask in range(16)]
classic += [f'lava-edge-{mask}' for mask in range(16)] + [f'lava-edge-{mask}-{frame}' for mask in range(16) for frame in range(1, 4)]
classic += [f'{animal}-{facing}' for animal in ('dog', 'turtle', 'crab') for facing in ('left', 'up', 'right', 'down')]
classic += [f'water-{frame}' for frame in range(4)]
classic += [f'fish-{fish}-{frame}-{facing}' for fish in ('gold', 'koi', 'minnow') for frame in range(4) for facing in ('left', 'up', 'right', 'down')]
classic += [f'grass-edge-{mask}' for mask in range(16)]
patterned_floors = ('grass', 'water', 'wood')
classic += [f'{floor}-floor-{index}' for floor in patterned_floors for index in range(16)]
classic += [f'{kind}-{facing}' for kind in ('player', 'charged') for facing in ('left', 'up', 'right', 'down')]
skin_sprites = [f'skin-{number}-{kind}-{facing}' for number in range(1, 8)
                for kind in ('player', 'charged') for facing in ('left', 'up', 'right', 'down')]
assert len(skin_sprites) == 56
classic += skin_sprites
classic += ['shadow', 'door-open', 'projectile'] + [f'sensor-{frame}' for frame in range(1, 9)]
classic += ['chest-closed', 'chest-open', 'chest-empty']
classic += [f'moss-lowered-{style}' for style in range(4)]
classic += [f'wall-{kind}-{mask}' for kind in WALL_KINDS for mask in WALL_MASKS]
classic += [f'moss-edge-{mask}' for mask in WALL_MASKS]
expected = [f'assets/shovey/sprites/{name}.png' for name in classic]
expected += [f'assets/shovey-landscape/sprites/{name}.png' for name in classic]
for path in expected:
    with Image.open(ROOT / path) as image:
        assert image.size == (128, 128) and image.mode == 'RGBA', path

# Shop icons are transparent standalone art, not opaque cells cut from the sheet.
shop_icons = ('chest-closed', 'chest-open', 'coins', 'dew', 'stall', 'book', 'check-in', 'trophy', 'profile', 'settings')
for name in shop_icons:
    path = ROOT / f'assets/shovey/shop/{name}.png'
    with Image.open(path) as image:
        assert image.size == (256, 256) and image.mode == 'RGBA', path
        assert all(image.getpixel(corner)[3] == 0 for corner in
                   ((0, 0), (255, 0), (0, 255), (255, 255))), path
        if name == 'stall':
            assert image.getpixel((105, 120))[3] == 0, 'Market serving window must reveal the cover'

# Lowered button walls retain a visible slab seam in every material, in both
# orientations; they must not disappear into an ordinary floor tile.
for folder in ('shovey', 'shovey-landscape'):
    for lowered, floor in [('door-open', 'tile-0')] + [(f'moss-lowered-{style}', f'tile-{99 + style}') for style in range(4)]:
        with Image.open(ROOT / f'assets/{folder}/sprites/{lowered}.png') as slab, Image.open(ROOT / f'assets/{folder}/sprites/{floor}.png') as plain:
            assert slab.tobytes() != plain.tobytes(), f'{lowered}: lowered wall looks like ordinary floor'
# Objects and decorations must reveal whichever tile is beneath them.
for kind in (1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13, 15, 16, 17, 19, 21, 25, 26, 27,
             28, 29, 33, 34, 35, 36, 37, 38, 40, 44, 45, 46, 50, 51, 52, 53, 54, 55,
             47, 48, 49, 56, 57, 58, 59, 71, 66, 67, 68, 69, 72, 73, 74, 75, 82, 83, 84, *range(85, 95), *range(104, 127), *range(131, 143), *range(150, 162), 165, *range(169, 173)):
    with Image.open(ROOT / f'assets/shovey/sprites/tile-{kind}.png') as picture:
        assert picture.getpixel((0, 0))[3] == 0, f'{kind}: object has an attached background'

paint_alpha = Image.open(ROOT / 'assets/shovey/sprites/tile-17.png').getchannel('A').tobytes()
with Image.open(ROOT / 'assets/shovey/sprites/tile-11.png') as trail:
    trail = trail.resize((32, 32), Image.Resampling.NEAREST)
    assert all(trail.getpixel((x, 16))[3] >= 220 for x in range(6, 26)), 'Trail bar is not horizontal'
    assert trail.getpixel((16, 11))[3] == 0 and trail.getpixel((16, 22))[3] == 0, 'Trail center should reveal the floor'
for kind in (15, 16, 50, 51, 52):
    assert Image.open(ROOT / f'assets/shovey/sprites/tile-{kind}.png').getchannel('A').tobytes() == paint_alpha, \
        f'{kind}: paint silhouette differs from the other colors'

# Modern source masters use smooth shading. Validate the packed artwork's
# content rather than the previous pixel palette or a particular duck bill.
atlas_spec = json.loads((ROOT / 'assets/shovey/sprites/atlas.json').read_text())
assert len(atlas_spec['pages']) == 2
login_page = next(page for page in atlas_spec['pages'] if page['image'] == 'login-skins.png')
terrain_page = next(page for page in atlas_spec['pages'] if page['image'] == 'terrain-edges.png')
assert len(terrain_page['frames']) == 2 * len(WALL_MASKS)
with Image.open(ROOT / 'assets/shovey/sprites' / terrain_page['image']) as terrain_atlas:
    assert list(terrain_atlas.size) == terrain_page['size'] and max(terrain_atlas.size) <= 1600
    for mask in WALL_MASKS:
        cuts = []
        for orientation in ('portrait', 'landscape'):
            x, y, w, h = terrain_page['frames'][f'{orientation}/moss-edge-{mask}']
            cuts.append(terrain_atlas.crop((x, y, x+w, y+h)))
        assert cuts[0].tobytes() == cuts[1].tobytes(), 'moss masks already use display directions'
        alpha = cuts[0].getchannel('A')
        for bit, box in ((1, (0,0,1,64)), (2, (0,0,64,1)), (4, (63,0,64,64)), (8, (0,63,64,64))):
            if not mask & bit:
                assert alpha.crop(box).getbbox() is None, ('moss material edge', mask, bit)
assert len(login_page['frames']) == 32
with Image.open(ROOT / 'assets/shovey/sprites' / login_page['image']) as login_atlas:
    assert list(login_atlas.size) == login_page['size']
    assert max(login_atlas.size) <= 1600
    for skin in (8, 9):
        for kind in ('player', 'charged'):
            for facing in ('left', 'up', 'right', 'down'):
                name = f'skin-{skin}-{kind}-{facing}'
                source = ROOT / 'assets/shovey/sprites' / (name + '.png')
                expected.append(source.relative_to(ROOT).as_posix())
                with Image.open(source) as sprite:
                    assert sprite.mode == 'RGBA' and sprite.size == (128, 128), name
                    x, y, w, h = login_page['frames']['portrait/' + name]
                    assert login_atlas.crop((x, y, x+w, y+h)).tobytes() == sprite.resize((64, 64), Image.Resampling.LANCZOS).tobytes(), name
                facings = ('left', 'up', 'right', 'down')
                other = facings[(facings.index(facing) + 3) % 4]
                assert login_page['frames']['landscape/' + name] == login_page['frames'][f'portrait/skin-{skin}-{kind}-{other}']
with Image.open(ROOT / 'assets/shovey/sprites/atlas.png') as atlas:
    assert list(atlas.size) == atlas_spec['size']
    unique = {}
    for name, rect in atlas_spec['frames'].items():
        x, y, w, h = rect
        assert w == h == 64 and x > 0 and y > 0
        assert x + w < atlas.width and y + h < atlas.height
        pixels = atlas.crop((x, y, x+w, y+h)).tobytes()
        assert pixels not in unique or unique[pixels] == rect, 'Duplicate atlas pixels'
        unique[pixels] = rect
    assert len(unique) == atlas_spec['unique_frames']
    assert atlas_spec['occupied_cells'] > .95
    assert len(atlas_spec['frames']) == 2 * (449 + len(patterned_floors) * 16 + len(WALL_KINDS) * 47)
    for orientation in ('portrait', 'landscape'):
        water = atlas_spec['frames'][f'{orientation}/tile-64']
        assert all(atlas_spec['frames'][f'{orientation}/water-{frame}'] == water for frame in range(4))
    for material in patterned_floors:
        floor = Image.new('RGBA', (256, 256))
        rectangles = set()
        for index in range(16):
            name = f'{material}-floor-{index}'
            x, y, w, h = atlas_spec['frames'][f'portrait/{name}']
            portrait = atlas.crop((x, y, x + w, y + h))
            rectangles.add((x, y))
            floor.paste(portrait, (index % 4 * 64, index // 4 * 64))
            x, y, w, h = atlas_spec['frames'][f'landscape/{name}']
            landscape = atlas.crop((x, y, x + w, y + h))
            assert portrait.transpose(Image.Transpose.ROTATE_90).tobytes() == landscape.tobytes(), name
        assert len(rectangles) == 16, material
        assert floor.crop((0, 0, 1, 256)).tobytes() == floor.crop((255, 0, 256, 256)).tobytes(), material
        assert floor.crop((0, 0, 256, 1)).tobytes() == floor.crop((0, 255, 256, 256)).tobytes(), material
    for kind in WALL_KINDS:
        rects = [atlas_spec['frames'][f'portrait/wall-{kind}-{mask}'] for mask in WALL_MASKS]
        assert len({tuple(rect) for rect in rects}) == 47, (kind, 'missing wall connection shape')
        x, y, w, h = atlas_spec['frames'][f'portrait/wall-{kind}-15']
        wall = atlas.crop((x,y,x+w,y+h))
        assert wall.crop((0,0,1,h)).tobytes() == wall.crop((w-1,0,w,h)).tobytes(), (kind,'horizontal seam')
        assert wall.crop((0,0,w,1)).tobytes() == wall.crop((0,h-1,w,h)).tobytes(), (kind,'vertical seam')

for path in ('assets/shovey/preview.png', 'assets/shovey-editor/preview.png'):
    with Image.open(ROOT / path) as image:
        assert image.size == (480, 288), path
for path in (ROOT / 'assets/shovey/levels').glob('*.png'):
    with Image.open(path) as image:
        assert image.size == (192, 320), path
for path in (ROOT / 'assets/shovey/levels-landscape').glob('*.png'):
    with Image.open(path) as image:
        assert image.size == (320, 192), path

# Screen rotation changes the board layout, without tipping houses, readable
# numbers or ordinary objects sideways. Directional art still follows the board.
for folder, names in (
        ('shovey/sprites', ('tile-0', 'tile-7', 'tile-21', 'tile-156', 'tile-157', *(f'tile-{kind}' for kind in range(158, 169)))),):
    for name in names:
        source = ROOT / 'assets' / folder / (name + '.png')
        target = ROOT / 'assets' / folder.replace('/', '-landscape/', 1) / (name + '.png')
        with Image.open(source) as portrait, Image.open(target) as landscape:
            assert portrait.convert('RGBA').tobytes() == landscape.convert('RGBA').tobytes(), \
                f'{name}: fixed artwork must stay upright'
for folder, names in (
        ('shovey/sprites', tuple(f'{animal}-{facing}' for animal in ('player', 'turtle', 'crab', 'fish-gold-0', 'fish-koi-0', 'fish-minnow-0') for facing in ('up', 'right', 'down', 'left'))),):
    for name in names:
        source = ROOT / 'assets' / folder / (name + '.png')
        target = ROOT / 'assets' / folder.replace('/', '-landscape/', 1) / (name + '.png')
        with Image.open(source) as portrait, Image.open(target) as landscape:
            facings = ('left', 'up', 'right', 'down')
            prefix, _, facing = name.rpartition('-')
            expected_name = prefix + '-' + facings[(facings.index(facing) + 3) % 4]
            expected_view = Image.open(source.with_name(expected_name + '.png')).convert('RGBA')
            assert expected_view.tobytes() == landscape.convert('RGBA').tobytes(), \
                f'{name}: directional artwork must select the upright view'

# Turning the board turns a / mirror into a \\ one and each laser a quarter
# turn on; landscape shows the upright picture of that piece, shadow below.
for kind, shown in ((150, 151), (151, 150), (152, 155), (153, 152), (154, 153), (155, 154),
                    (169, 172), (170, 169), (171, 170), (172, 171)):
    portrait = ROOT / f'assets/shovey/sprites/tile-{shown}.png'
    landscape = ROOT / f'assets/shovey-landscape/sprites/tile-{kind}.png'
    assert portrait.read_bytes() == landscape.read_bytes(), f'tile-{kind}: landscape must show tile-{shown} upright'

# Landscape maps direction to an upright, separately drawn duck view.
facings = ('left', 'up', 'right', 'down')
for index, facing in enumerate(facings):
    portrait = ROOT / f'assets/shovey/sprites/dog-{facings[(index + 3) % 4]}.png'
    landscape = ROOT / f'assets/shovey-landscape/sprites/dog-{facing}.png'
    assert portrait.read_bytes() == landscape.read_bytes(), f'Duck {facing} was rotated instead of redrawn'

listed = set()
for folder in ('assets/shovey', 'assets/shovey-landscape', 'assets/shovey-editor'):
    art = json.loads((ROOT / folder / 'art.json').read_text())
    for item in art['files']:
        data = (ROOT / folder / item['path']).read_bytes()
        assert hashlib.sha256(data).hexdigest() == item['sha256'], item['path']
        assert item['depicts'], item['path']
        listed.add(f'{folder}/{item["path"]}')
missing = (set(expected) | {f'assets/shovey/shop/{name}.png' for name in shop_icons}) - listed
assert not missing, f'Not described in art.json: {sorted(missing)[:5]}'

# Every sound the view plays is a short mono 16-bit 22050 Hz WAV, described
# in its folder's sounds.json.
view = (ROOT / 'game/play/shovey_view.lua').read_text()
audio = re.search(r'local audio = \{([^}]+)\}', view)
assert audio and '"assets/shovey/sounds/" .. audio[event] .. ".wav"' in view
played = sorted(f'assets/shovey/sounds/{name}.wav' for name in re.findall(r'"([a-z]+)"', audio[1]))
assert len(played) == len(set(played)) == 9, 'Classic must keep all nine event sounds'
for path in played:
    folder, name = path.split('/sounds/')
    described = {item['file']: item for item in json.loads((ROOT / folder / 'sounds.json').read_text())['files']}
    item = described[f'sounds/{name}']
    assert hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == item['sha256'], path
    assert item['what'] and item['prompt'] and item['model'], path
    with wave.open(str(ROOT / path)) as sound:
        assert (sound.getnchannels(), sound.getsampwidth(), sound.getframerate()) == (1, 2, 22050), path
        assert 0.1 <= sound.getnframes() / 22050 <= 1.5, path
print(f'Assets: {len(expected)} sprites, {len(shop_icons)} shop icons, two cards and {len(played)} sounds present, sized and described')
