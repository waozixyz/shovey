#!/usr/bin/env python3
"""Build local apps apps.json declares into a portable app bundle
(build/games/*.zx).

Each catalog.json names its entry, source, assets and locales. Hosts such as
Arcade read the same apps.json and build the same bundles from this package.

    python3 scripts/build-bundles.py [--ziran /path/to/ziran]
"""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
from player import compiler, digest

ROOT = Path(__file__).resolve().parents[1]
# A bundle may hold only its own assets/<name>/ folder. A game that draws
# another's pictures lists copies in shared_assets.json beside its catalog.

# What a bundle leaves out of its staged folder, which the web page and the
# private editors still use whole, is listed in bundle.json beside the
# catalog (see leave_out); Arcade's game build reads the same file.
LEAVE_OUT_FILE = 'bundle.json'


def leave_out(manifest, release):
    """The top-level names (glob patterns) of an app's assets its bundle leaves out."""
    path = (ROOT / manifest).with_name(LEAVE_OUT_FILE)
    rules = json.loads(path.read_text()) if path.exists() else {}
    return rules.get('leave_out', []) + (rules.get('release_leave_out', []) if release else [])


def bundle_assets(manifest, name, staged, release):
    """The asset folder the bundle packs: the staged one, or a copy without
    what the bundle leaves out, its manifest listing only what remains."""
    patterns = leave_out(manifest, release)
    if not patterns:
        return staged / 'assets'
    resources = staged / 'assets' / name
    kept = ROOT / 'build/game-bundle-assets' / name
    if kept.exists():
        shutil.rmtree(kept)
    left_out = {path.name for pattern in patterns for path in resources.glob(pattern)}
    shutil.copytree(resources, kept / 'assets' / name,
                    ignore=lambda folder, names: [item for item in names if Path(folder) == resources and item in left_out])
    art_path = kept / 'assets' / name / 'art.json'
    if art_path.exists():
        art = json.loads(art_path.read_text())
        art['files'] = [item for item in art['files'] if (art_path.parent / item['path']).is_file()]
        art_path.write_text(json.dumps(art, indent=2) + '\n')
    return kept / 'assets'


def translations(descriptor):
    """Every translated string of one edition, as staged locale files and
    as JSON for current resource consumers."""
    blocks_by_language, values_by_language = {}, {}
    for locale in sorted((ROOT / descriptor['locales']).glob('*.txt')):
        blocks, values = [], {}
        for block in locale.read_text().split('---\n'):
            # Entries may be separated by blank lines.
            block = block.lstrip('\n')
            lines = block.splitlines()
            if lines and lines[0].startswith('[' + descriptor['locale_prefix']):
                blocks.append(block.rstrip() + '\n---\n')
                values[lines[0][1:-1]] = '\n'.join(lines[1:]).rstrip()
        blocks_by_language[locale.name] = ''.join(blocks)
        values_by_language[locale.stem] = values
    return blocks_by_language, json.dumps(values_by_language, ensure_ascii=False)


def build(ziran=None):
    executable = str(ziran or compiler())
    local = []
    for app in json.loads((ROOT / 'apps.json').read_text())['apps']:
        # An external descriptor may be absent: its private source and output
        # belong exclusively to the separately published package.
        if app.get('external'):
            continue
        descriptor = json.loads((ROOT / app['manifest']).read_text())
        for key in ('assets', 'name', 'id', 'source', 'entry', 'command', 'preview', 'runtime'):
            descriptor[key]
        runtime = descriptor['runtime']
        if (runtime.get('format') != 'ZX02' or runtime.get('contract') != 'ziran/app/protocol'
                or runtime.get('minimum_api') != 1 or runtime.get('drawing') != 'love'
                or runtime.get('broker') != 'shovey-host'):
            raise ValueError('Hosted Shovey requires its current command drawing adapter')
        source = ROOT / descriptor['source']
        if not source.is_file() or source.suffix != '.tsx':
            raise ValueError(f'Current hosted source missing: {source}')
        local.append((app, descriptor))
    if not local:
        return
    subprocess.run(['python3', str(ROOT / 'scripts/prepare-guest-resources.py')], cwd=ROOT, check=True)
    output = ROOT / 'build/games'
    output.mkdir(parents=True, exist_ok=True)
    for app, descriptor in local:
        name = descriptor['name']
        image = output / f'{name}.zx'
        subprocess.run([executable, 'build', str(ROOT / descriptor['source']), '--target', 'zx02', '-o', str(image)], cwd=ROOT, check=True)
        with image.open('rb') as stream:
            magic = stream.read(4)
        if magic != b'ZX02':
            raise ValueError(f'Compiler did not produce a current ZX02 image: {image}')
        shutil.copyfile(ROOT / descriptor['preview'], output / f'{name}-preview.png')
        receipt = dict(descriptor, image=image.name, bytes=image.stat().st_size, sha256=digest(image))
        (output / f'{name}.json').write_text(json.dumps(receipt, indent=2) + '\n')
        print(f'built {image.relative_to(ROOT)} ({image.stat().st_size // 1024} KiB)')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--ziran', type=Path)
    args = parser.parse_args()
    build(args.ziran)
