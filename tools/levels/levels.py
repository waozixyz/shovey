#!/usr/bin/env python3
"""Validate authored level files and draw level-select pictures.

The private editor reads levels/classic.json. The player reads levels/approved.json.
Each row is 12 cells written as two hexadecimal digits per cell.

    python3 tools/levels/levels.py validate          # check campaign and private authoring data
    python3 tools/levels/levels.py previews          # draw every level picture in both orientations
"""
import argparse
import json
import re
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'scripts'))
from level_rules import validate_star_spacing
from wall_tiles import WALL_KINDS, wall_name, wall_overlay, pit_floor
from ground_cover import composite as composite_cover

WIDTH, HEIGHT = 12, 20
CELLS = WIDTH * HEIGHT

# Classic kinds that are pieces standing on the floor rather than floor.
CLASSIC_PIECES = {1, 2, 3, 9, 141, 19, 28, 36, 37, 38, 40, 72, 150, 151, 168}
CLASSIC_ON_FLOOR = {15, 16, 17, 21, 25, 26, 27, 33, 34, 35}
CLASSIC_PLAYER = 10
CLASSIC_WALL_FLOORS = {12: 0, 14: 0, 62: 0, 63: 0, 76: 0,
                       **{95 + i: 99 + i for i in range(4)},
                       **{127 + i: 99 + i for i in range(4)}, 164: 163}


def load(edition, directory=None):
    directory = directory or ROOT / 'levels'
    path = directory / f'{edition}.json'
    if not path.exists():
        # The repository carries only the published campaign; the full level
        # files stay private with the developer.
        return json.loads((directory / 'approved.json').read_text())['levels']
    data = json.loads(path.read_text())
    levels = data['levels']
    if not levels or [level['number'] for level in levels] != list(range(1, len(levels) + 1)):
        raise SystemExit(f'{edition}: levels must be numbered from 1 without gaps')
    return levels


def cells(rows):
    if len(rows) != HEIGHT or any(not re.fullmatch(r'[0-9a-fA-F]{24}', row) for row in rows):
        raise SystemExit('Every board has 20 rows of 12 two-digit cells')
    text = ''.join(rows)
    return [int(text[at:at + 2], 16) for at in range(0, len(text), 2)]


def engine_level(level):
    # Older players ignore this optional field and replay the compatible board.
    # New players ship the variant and replace only its exact retired board.
    return dict(level, **level.get('engine_variant', {}))


TILES = {0, 4, 5, 6, 12, 14, 47, 48, 49, *range(57, 79), *range(95, 104),
         *range(127, 131), 162, 163, 164, 166}
DECORATIONS = {0, 57, 58, 59, 84, 106, 122, *range(135, 143), *range(158, 162), 165}


def validate_level(level, label=None):
    label = label or f'Classic {level["number"]}'
    validate_star_spacing(cells(level['cells']), label)
    if 'tiles' in level and not set(cells(level['tiles'])) <= TILES:
        raise ValueError(f'{label}: invalid floor or wall tile')
    if 'decorations' in level and ('tiles' not in level or not set(cells(level['decorations'])) <= DECORATIONS):
        raise ValueError(f'{label}: invalid decoration layer')
    route = level.get('solution', '')
    if not isinstance(route, str) or not re.fullmatch('[0123ft]{0,60000}', route):
        raise ValueError(f'{label}: invalid solution')
    if 'engine_variant' in level:
        variant = engine_level(level)
        del variant['engine_variant']
        validate_level(variant, f'{label} engine variant')


def editor_starter_levels():
    """An authored starter puzzle for the standalone editor, without story data."""
    pieces, tiles = [0] * CELLS, [0] * CELLS
    pieces[13], pieces[14], pieces[15], pieces[25] = 10, 9, 18, 7
    for at in range(CELLS):
        if at < WIDTH or at >= CELLS - WIDTH or at % WIDTH in (0, WIDTH - 1):
            tiles[at] = 12
    def rows(values):
        return [''.join(f'{kind:02x}' for kind in values[at:at + WIDTH]) for at in range(0, CELLS, WIDTH)]
    level = dict(number=1, cells=rows(pieces), tiles=rows(tiles), decorations=rows([0] * CELLS), solution='203')
    return [level, dict(level, number=2, solution='')]


def hidden_levels(approved, directory):
    """The private 175a/175b beaches and the public 29a chest."""
    path = directory / 'secret.json'
    beaches = json.loads(path.read_text())['levels'] if path.exists() else []
    if beaches and [level.get('name') for level in beaches] != ['175a', '175b']:
        raise ValueError('The secret beaches must be 175a and 175b in order')
    chests = [level for level in approved.get('hidden_levels', []) if level.get('name') == '29a']
    if len(chests) != 1:
        raise ValueError('One approved hidden 29a room is required')
    return [*beaches, *chests]


def validate(directory):
    approved_path = directory / 'approved.json'
    classic_path = directory / 'classic.json'
    documents = [path for path in (approved_path, classic_path) if path.is_file()]
    if not documents:
        raise ValueError(f'{directory}: no Classic campaign files')
    count = 0
    for path in documents:
        document = json.loads(path.read_text())
        entries = document['levels']
        if document.get('edition') != 'classic' or document.get('width', WIDTH) != WIDTH or document.get('height', HEIGHT) != HEIGHT:
            raise ValueError(f'{path}: expected a {WIDTH} by {HEIGHT} Classic campaign')
        if [level['number'] for level in entries] != list(range(1, len(entries) + 1)):
            raise ValueError(f'{path}: levels must be numbered from 1 without gaps')
        for level in entries:
            validate_level(level)
        count += len(entries)
        if path == approved_path:
            for level in hidden_levels(document, directory):
                validate_level(level, f'Hidden {level["name"]}')
                count += 1
    print(f'validated {count} Classic boards')
    return 0


class Sprites:
    """Sprites scaled once to the preview cell size."""

    def __init__(self, folder, cell):
        from PIL import Image
        self.Image = Image
        self.folder = folder
        self.cell = cell
        self.cache = {}

    def get(self, name):
        if name not in self.cache:
            image = self.Image.open(self.folder / f'{name}.png').convert('RGBA')
            self.cache[name] = image.resize((self.cell, self.cell), self.Image.LANCZOS)
        return self.cache[name]


def save(image, path):
    # A shared palette keeps 350 pictures small without visible banding.
    image = image.convert('RGB').quantize(colors=192, method=2, dither=1)
    path.parent.mkdir(parents=True, exist_ok=True)
    # A caller can prepare assets on a different filesystem from this package.
    # Stage on the destination filesystem so the final PNG replaces atomically;
    # hide incomplete files from scanners of the level pictures.
    import tempfile
    staging = path.parent / '.preview-staging'
    staging.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=staging, suffix='.png', delete=False) as stream:
        temporary = Path(stream.name)
    try:
        image.save(temporary, format='PNG', optimize=True)
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def previews(cell, output=None, directory=None, *, entries=None):
    from PIL import Image
    output = output or ROOT / 'assets/shovey'
    for folder in ("levels", "levels-landscape"):
        (output / folder).mkdir(parents=True, exist_ok=True)
    size = (WIDTH * cell, HEIGHT * cell)
    turned_size = (HEIGHT * cell, WIDTH * cell)
    sprites = Sprites(ROOT / 'assets/shovey/sprites', cell)
    turned_sprites = Sprites(ROOT / 'assets/shovey-landscape/sprites', cell)
    if entries is None:
        entries = load('classic', directory)
    for entry in entries:
        level = engine_level(entry)
        board = cells(level['cells'])
        floor_tiles = cells(level['tiles']) if 'tiles' in level else [77 if kind == 7 else 0 for kind in board]
        decorations = cells(level['decorations']) if 'decorations' in level else [0] * CELLS
        walls = [kind if kind in WALL_KINDS else floor_tiles[at] for at, kind in enumerate(board)]
        for at, kind in enumerate(board):
            if kind in {105, 117, 119, 121}:
                walls[at] = 0
        image = Image.new('RGBA', size)
        turned = Image.new('RGBA', turned_size)
        for at, kind in enumerate(board):
            x, y = at % WIDTH * cell, at // WIDTH * cell
            display = (WIDTH - 1 - at % WIDTH) * HEIGHT + at // WIDTH
            turned_x, turned_y = display % HEIGHT * cell, display // HEIGHT * cell
            tile = floor_tiles[at]
            if kind in {105, 117, 119, 121} and tile in CLASSIC_WALL_FLOORS:
                tile = CLASSIC_WALL_FLOORS[tile]
            if tile in {4, 5, 6, 47, 48, 49}:
                backing = f'tile-{pit_floor(at, floor_tiles)}'
                image.alpha_composite(sprites.get(backing), (x, y))
                turned.alpha_composite(turned_sprites.get(backing), (turned_x, turned_y))
            image.alpha_composite(sprites.get(wall_name(tile, at, walls)), (x, y))
            turned.alpha_composite(turned_sprites.get(wall_name(tile, at, walls, True)), (turned_x, turned_y))
            if tile == 63:
                image.alpha_composite(sprites.get(wall_overlay(tile, at, walls)), (x, y))
                turned.alpha_composite(turned_sprites.get(wall_overlay(tile, at, walls, True)), (turned_x, turned_y))
            if decorations[at]:
                composite_cover(image, sprites.get(f'tile-{decorations[at]}'), decorations[at], at, (x, y))
                composite_cover(turned, turned_sprites.get(f'tile-{decorations[at]}'), decorations[at], at, (turned_x, turned_y))
            if kind == CLASSIC_PLAYER:
                image.alpha_composite(sprites.get('player-up'), (x, y))
                turned.alpha_composite(turned_sprites.get('player-up'), (turned_x, turned_y))
            elif kind != 0:
                composite_cover(image, sprites.get(wall_name(kind, at, walls)), kind, at, (x, y))
                composite_cover(turned, turned_sprites.get(wall_name(kind, at, walls, True)), kind, at, (turned_x, turned_y))
                if kind == 63:
                    image.alpha_composite(sprites.get(wall_overlay(kind, at, walls)), (x, y))
                    turned.alpha_composite(turned_sprites.get(wall_overlay(kind, at, walls, True)), (turned_x, turned_y))
        save(image, output / f'levels/{level["number"]}.png')
        save(turned, output / f'levels-landscape/{level["number"]}.png')
    print(f"drew {len(entries)} level pictures")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest='command', required=True)
    command = commands.add_parser('validate', aliases=('generate',))
    command.add_argument('--check', action='store_true', help=argparse.SUPPRESS)
    command.add_argument('--levels', type=Path, default=ROOT / 'levels')
    command = commands.add_parser('previews')
    command.add_argument('--levels', type=Path, default=ROOT / 'levels')
    command.add_argument('--cell', type=int, default=16)
    command.add_argument('--output', type=Path)
    args = parser.parse_args()
    if args.command == 'previews':
        return previews(args.cell, args.output, args.levels)
    return validate(args.levels)


if __name__ == '__main__':
    sys.exit(main())
