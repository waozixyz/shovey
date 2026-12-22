"""Pack the login-exclusive skins without rebuilding the existing atlas."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
FACINGS = ('down', 'left', 'right', 'up')


def pack(description):
    folder = ROOT / 'assets/shovey/sprites'
    pitch = 66
    image = Image.new('RGBA', (pitch * 4, pitch * 4))
    frames = {}
    for skin in (8, 9):
        for charged, kind in enumerate(('player', 'charged')):
            row = (skin - 8) * 2 + charged
            for column, facing in enumerate(FACINGS):
                name = f'skin-{skin}-{kind}-{facing}'
                with Image.open(folder / (name + '.png')) as source:
                    sprite = source.convert('RGBA').resize((64, 64), Image.Resampling.LANCZOS)
                x, y = column * pitch + 1, row * pitch + 1
                image.paste(sprite, (x, y))
                for box, position in (((0, 0, 64, 1), (x, y-1)),
                                      ((0, 63, 64, 64), (x, y+64)),
                                      ((0, 0, 1, 64), (x-1, y)),
                                      ((63, 0, 64, 64), (x+64, y))):
                    image.paste(sprite.crop(box), position)
                frames['portrait/' + name] = [x, y, 64, 64]
    # Landscape turns the board counterclockwise, while the orb stays upright.
    for skin in (8, 9):
        for kind in ('player', 'charged'):
            for facing, source in zip(FACINGS, ('right', 'down', 'up', 'left')):
                frames[f'landscape/skin-{skin}-{kind}-{facing}'] = frames[f'portrait/skin-{skin}-{kind}-{source}']
    path = folder / 'login-skins.png'
    image.save(path, optimize=True)
    description['pages'] = [page for page in description.get('pages', []) if page['image'] != path.name]
    description['pages'].append({'image': path.name, 'size': list(image.size), 'frames': frames})
    return description


def describe():
    path = ROOT / 'assets/shovey/art.json'
    art = json.loads(path.read_text())
    new = {}
    for skin, title in ((8, 'Meadow'), (9, 'Starlight')):
        for kind in ('player', 'charged'):
            for facing in FACINGS:
                name = f'sprites/skin-{skin}-{kind}-{facing}.png'
                new[name] = f'{title} login-exclusive skin, {kind}, facing {facing}; AI-generated bitmap artwork'
        new[f'shop/profile-skin-{skin}-96.png'] = f'{title} login-exclusive skin portrait'
    new['sprites/login-skins.png'] = 'Packed login-exclusive skins, both orientations, 64px frames with one-pixel borders'
    art['files'] = [entry for entry in art['files'] if entry['path'] not in new]
    for name, depicts in new.items():
        art['files'].append({'path': name, 'depicts': depicts,
                             'sha256': hashlib.sha256((path.parent / name).read_bytes()).hexdigest()})
    path.write_text(json.dumps(art, indent=2) + '\n')


if __name__ == '__main__':
    path = ROOT / 'assets/shovey/sprites/atlas.json'
    description = pack(json.loads(path.read_text()))
    path.write_text(json.dumps(description, indent=2) + '\n')
    subprocess.run([sys.executable, ROOT / 'scripts/sprite_frames.py'], check=True)
    describe()
