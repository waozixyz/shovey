"""Check the portable asset ZIP or supplied public ZIP/APK/AAB and embedded guest ZX files."""
import json
import mmap
from pathlib import Path
import subprocess
import sys
import tempfile
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / 'scripts'), str(ROOT)]
import player
from tools.levels.levels import previews

CATALOG = 'levels/approved.boards'
PREVIEWS = 'assets/shovey/previews/'


def unpack(path, pictures):
    if path.suffix == '.zx':
        player.check_image(path)
        with path.open('rb') as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as image:
            assert image.find(CATALOG.encode()) >= 0, path
            for name, file in pictures.items():
                assert image.find(name.encode()) >= 0, name
                assert image.find(file.read_bytes()) >= 0, f'{path}: missing preview data for {name}'
            start = image.find(b'SHOVEYBOARDS 1\n')
            assert start >= 0, f'{path}: missing embedded catalog'
            end = image.find(b'\0', start)
            assert end > start, path
            return image[start:end]
    prefix = {'.apk': 'assets/', '.aab': 'base/assets/'}.get(path.suffix, '')
    with ZipFile(path) as archive:
        names = [name[len(prefix):] for name in archive.namelist() if name.startswith(prefix)]
        assert names.count(CATALOG) == 1, f'{path}: missing or duplicate {CATALOG}'
        assert 'levels/secret.json' not in names, f'{path}: private levels in public package'
        assert sorted(n for n in names if n.startswith(PREVIEWS)) == sorted(pictures), path
        for name, file in pictures.items():
            assert archive.read(prefix + name) == file.read_bytes(), f'{path}: wrong {name}'
        return archive.read(prefix + CATALOG)


def verify(data, entries, chest):
    def check(entry, label, board, route):
        effective = entry | entry.get('engine_variant', {})
        layers = ('cells', 'tiles', 'decorations')
        expected = ''.join(''.join(effective.get(layer, [])) for layer in layers)
        assert board == expected, f'wrong board for {label}'
        assert route == effective['solution'], f'wrong solution for {label}'

    lines = data.decode('ascii').split('\n')
    assert lines[:2] == ['SHOVEYBOARDS 1', str(len(entries))], 'invalid catalog header or count'
    assert len(lines) == 2 * len(entries) + 6 and lines[-1] == '', 'wrong catalog length'
    for number, entry in enumerate(entries, 1):
        assert entry['number'] == number
        check(entry, number, lines[2 * number], lines[2 * number + 1])
    assert lines[-4] == '29a', 'missing chest level'
    check(chest, '29a', lines[-3], lines[-2])


def main(work, paths):
    source = json.loads((ROOT / 'levels/approved.json').read_text())
    entries = source['levels']
    chest, = [entry for entry in source['hidden_levels'] if entry['name'] == '29a']
    if not paths:
        paths = [player.asset_archive(work)]
    expected = work / 'expected'
    previews(10, expected, entries=entries)
    pictures = {PREVIEWS + f'{folder}/{level}.png': expected / folder / f'{level}.png'
                for folder in ('levels', 'levels-landscape') for level in range(1, len(entries) + 1)}
    runtime = work / 'offline'
    (runtime / 'levels').mkdir(parents=True)
    probe = work / 'probe'
    subprocess.run([player.compiler(), 'build', 'tests/packaged_catalog.lua', '--target', 'native',
                    '-o', probe], cwd=ROOT, check=True)
    for path in paths:
        print(f'Checking {path}', flush=True)
        data = unpack(path, pictures)
        verify(data, entries, chest)
        (runtime / CATALOG).write_bytes(data)
        subprocess.run([probe], cwd=runtime, check=True)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='shovey-catalog-') as directory:
        main(Path(directory), [Path(name) for name in sys.argv[1:]])
