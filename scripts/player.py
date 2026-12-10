#!/usr/bin/env python3
"""Build Shovey's player, the standalone game people download, from this
package's own lock: its games, the shared Apps controller, the account
Profile and the native host for Linux, Windows, Android and the browser.

It is the host Arcade's standalone Shovey had: the collection keeps the
identity arcade.shovey-player, and the host the record folders and account
it used, so existing players keep their progress. Run `make levels
landscape` first; `make player-*` does.

    python3 scripts/player.py covers      remake assets/player after art changes
    python3 scripts/player.py collection  build/player/shovey.zx, shovey.json, entity.zx
    python3 scripts/player.py linux       build/player/linux and its download
    python3 scripts/player.py zx          build/player/zx/shovey-player.zx for ZX Runner
    python3 scripts/player.py windows     build/player/windows and its download (MinGW)
    python3 scripts/player.py android [--release | --gplay | --bundle]
    python3 scripts/player.py site --release DIR [--output DIR]
"""
import argparse
import fcntl
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import time
import zipfile

import build_artifacts
from locale_code import translation_code

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/player'
COVERS = ROOT / 'assets/player'
# Copies of a private game's covers stay out of the public repository too.
PRIVATE_COVERS = ROOT / 'assets/player-private'
PRIVATE_APP = ROOT / 'src/island/app.json'
CONTROLLER_SHA256 = ROOT / 'packaging/apps-controller.sha256'
DOWNLOADS = ROOT / 'build/downloads'
# The collection's identity and the record folders it names stay those of
# Arcade's standalone Shovey.
COLLECTION_ID = 'arcade.shovey-player'
MAX_PAYLOAD_BYTES = 64 * 1024 * 1024
# The desktop download: the player beside its collection, Profile and the
# small pictures it shows while the collection opens.
LINUX_DATA = ['shovey.zx', 'shovey.json', 'entity.zx', 'startup/shovey/title-portrait.png',
              'startup/shovey/title-landscape.png', 'startup/shovey/logo.png']
WINDOWS_DATA = ['shovey.zx', 'shovey.json', 'entity.zx', 'kryon-font.ttf']
ZX_PLAYER = 'shovey-player.zx'


def environment():
    return build_artifacts.environment()


def test_driver_defines():
    """Include Kryon's test transport only for an explicitly requested test build."""
    return ['--define', 'KRYON_TEST_DRIVER'] if os.environ.get('KRYON_TEST_DRIVER') else []


def debug_defines():
    """Enable debug-only features (such as Island) only in explicit debug builds."""
    return ['--define', 'SHOVEY_DEBUG'] if os.environ.get('SHOVEY_DEBUG') else []


def run(command, **options):
    options.setdefault('env', environment())
    subprocess.run([str(part) for part in command], check=True, **options)


def lock():
    return [] if (ROOT / 'ziran.local.toml').exists() else ['--locked']


def package(name):
    """A locked package's checkout, a transitive one included."""
    tool = str(ROOT / 'scripts/ziran.sh')
    return Path(subprocess.check_output([tool, 'pkg', 'path', name, *lock()], cwd=ROOT, text=True,
                                        env=environment()).strip())


def toolchain():
    """The selected package toolchain; Ziran owns its bootstrap and tools."""
    return package('ziran')


def ziran():
    """The compiler this package locks."""
    return str(toolchain() / 'build/bin/ziran')


def release():
    """This release's version and Android version code, as scripts/update_version.sh wrote them."""
    version = json.loads((ROOT / 'version.json').read_text())
    current = re.search(r'^## \[([0-9.]+)\]', (ROOT / 'src/CHANGELOG.md').read_text(), re.M)
    if not current or current[1] != version['version']:
        raise SystemExit('Run scripts/update_version.sh: version.json differs from src/CHANGELOG.md')
    return version


def edition_version(manifest):
    """An edition's version: the newest release in the changelog beside its catalog."""
    changelog = (ROOT / manifest).with_name('CHANGELOG.md')
    current = re.search(r'^## \[([0-9.]+)\]', changelog.read_text(), re.M)
    if not current:
        raise SystemExit(f'{changelog} needs a numeric release entry')
    return current[1]


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def zx_revision(bundle):
    """The executable revision a ZX header names (the u32 after its magic)."""
    with Path(bundle).open('rb') as stream:
        return int.from_bytes(stream.read(8)[4:8], 'little')


# The games.

def island_package(record=False):
    """Build private bytecode separately; --record updates public metadata only."""
    if not PRIVATE_APP.is_file():
        raise SystemExit('Island package building requires its private local source')
    from island_campaign import generate
    generate()
    private = json.loads(PRIVATE_APP.read_text())
    manifest = ROOT / private['manifest']
    app = dict(manifest=manifest, descriptor=json.loads(manifest.read_text()), private=True,
               external=False, cover=private.get('cover'), requires=[],
               shared_records=[], enabled=True)
    build_games([app])
    descriptor_path = ROOT / 'packaging/island.json'
    descriptor = json.loads(descriptor_path.read_text())
    bundle = OUT / 'games/shovey-island.zx'
    exact = dict(sha256=digest(bundle), bytes=bundle.stat().st_size, version=edition_version(manifest))
    if record:
        descriptor_path.write_text(json.dumps(descriptor | exact, indent=2) + '\n')
    elif any(descriptor.get(key) != value for key, value in exact.items()):
        raise SystemExit('Island differs from its public descriptor; review then use island-package --record')
    print('Island compiled package matches its public descriptor')


def declared_apps(*, include_disabled=False):
    """The apps apps.json declares, with their catalogs, in dependency order."""
    declaration = json.loads((ROOT / 'apps.json').read_text())
    apps = []
    # The public Island descriptor is reproducible without its private source.
    # Presence of private files never changes the public collection's contents.
    for app in declaration['apps']:
        manifest = ROOT / app['manifest']
        apps.append(dict(manifest=manifest, descriptor=json.loads(manifest.read_text()), private=False,
                         external=app.get('external', False), standalone_bundle=app.get('standalone_bundle'),
                         cover=app.get('cover'), requires=app.get('requires', []),
                         shared_records=app.get('shared_records', []), enabled=app.get('enabled', True)))
    by_id = {app['descriptor']['id']: app for app in apps}
    ordered, complete = [], set()

    def visit(app, visiting=()):
        identifier = app['descriptor']['id']
        if identifier in visiting:
            raise ValueError('Cyclic game dependency')
        if identifier in complete:
            return
        for dependency in app['requires']:
            if dependency not in by_id or (app['enabled'] and not by_id[dependency]['enabled']):
                raise ValueError(f'{identifier}: missing dependency {dependency}')
            visit(by_id[dependency], (*visiting, identifier))
        complete.add(identifier)
        ordered.append(app)

    for app in apps:
        visit(app)
    return declaration, [app for app in ordered if include_disabled or app['enabled']]


def shared_assets(app):
    path = app['manifest'].with_name('shared_assets.json')
    return json.loads(path.read_text()) if path.exists() else {}


def shared_copies(app):
    shared = shared_assets(app)
    return shared.get('copies', []) + shared.get('release_copies', [])


def share_resources(app, apps, resources, staged):
    """Alias only complete, byte-identical resources from a declared dependency,
    so an add-on such as the editor does not pack Classic's pictures twice."""
    by_id = {item['descriptor']['id']: item for item in apps}
    links = []
    for dependency in app['requires']:
        original = by_id[dependency]
        descriptor = original['descriptor']
        prefixes = [{'from': descriptor['assets'], 'to': ''}, *shared_copies(original)]
        original_root = staged / descriptor['name'] / 'assets' / descriptor['name']
        for copy in shared_copies(app):
            for prefix in prefixes:
                try:
                    relative = Path(copy['from']).relative_to(prefix['from'])
                except ValueError:
                    continue
                target = resources / copy['to']
                source = original_root / prefix['to'] / relative
                if not target.exists() or not source.exists() or target.is_dir() != source.is_dir():
                    continue
                if target.is_dir():
                    files = [p for p in target.rglob('*') if p.is_file()]
                    if not files or any(not (source / p.relative_to(target)).is_file() or
                                        p.read_bytes() != (source / p.relative_to(target)).read_bytes() for p in files):
                        continue
                    suffix = '/'
                else:
                    if target.read_bytes() != source.read_bytes():
                        continue
                    suffix = ''
                links.append(dict(dependency=dependency,
                    path=f'assets/{app["descriptor"]["name"]}/{Path(copy["to"]).as_posix()}' + suffix,
                    source=f'assets/{descriptor["name"]}/{(Path(prefix["to"]) / relative).as_posix()}' + suffix))
                if target.is_dir():
                    shutil.rmtree(target)
                else:
                    target.unlink()
                break
    if len(links) > 16:
        raise ValueError('Too many shared resource links')
    return dict(dependencies=app['requires'], resources=links)


def leave_out(rules_path, resources, release_build):
    """Removes what the game's bundle.json says its bundle leaves out."""
    rules = json.loads(rules_path.read_text()) if rules_path.exists() else {}
    patterns = rules.get('leave_out', []) + (rules.get('release_leave_out', []) if release_build else [])
    for pattern in patterns:
        for path in resources.glob(pattern):
            if path.is_dir():
                shutil.rmtree(path)
            else:
                path.unlink()
    art_path = resources / 'art.json'
    if patterns and art_path.exists():
        art = json.loads(art_path.read_text())
        art['files'] = [item for item in art['files'] if (resources / item['path']).is_file()]
        art_path.write_text(json.dumps(art, indent=2) + '\n')


def build_games(apps):
    """Each enabled game's portable bundle, built as Arcade builds it."""
    staged_root, games = OUT / 'game-assets', OUT / 'games'
    games.mkdir(parents=True, exist_ok=True)
    by_id = {app['descriptor']['id']: app for app in apps}
    sys.path.insert(0, str(ROOT / 'scripts'))
    from release_assets import prepare_release_assets, pack_sprite_atlases
    for app in apps:
        manifest, descriptor = app['manifest'], app['descriptor']
        if app.get('external'):
            continue
        if descriptor['kind'] != 'game' or descriptor['contract_version'] != 1 or descriptor['module_api'] != 2:
            raise ValueError(f'{manifest}: not a game for the player')
        name = descriptor['name']
        staged = staged_root / name
        shutil.rmtree(staged, ignore_errors=True)
        resources = staged / 'assets' / name
        resources.mkdir(parents=True)
        shutil.copytree(ROOT / descriptor['assets'], resources, dirs_exist_ok=True)
        for copy in shared_assets(app).get('release_copies', []):
            # prepare_release_assets composes these pictures from the approved campaign.
            (resources / copy['to']).mkdir(parents=True, exist_ok=True)
        for copy in shared_assets(app).get('copies', []):
            source, target = ROOT / copy['from'], resources / copy['to']
            target.parent.mkdir(parents=True, exist_ok=True)
            if source.is_dir():
                shutil.copytree(source, target)
            else:
                shutil.copyfile(source, target)
        (resources / 'catalog.json').write_text(json.dumps(
            {key: value for key, value in descriptor.items() if key not in ('build_defines', 'prepare_assets')},
            indent=2) + '\n')
        defines = descriptor.get('build_defines', [])
        if 'SHOVEY_RELEASE' in defines:
            # Classic's own pictures must exist for the editor's copies to alias them.
            if not app['requires']:
                (resources / 'levels').mkdir(exist_ok=True)
            prepare_release_assets(ROOT, resources)
        leave_out(manifest.with_name('bundle.json'), resources, 'SHOVEY_RELEASE' in defines)
        # ModernImage resolves the preserved public sprite names to atlas
        # rectangles. Loose authoring PNGs must not duplicate those pixels in
        # the download (or the Classic/editor shared-resource aliases).
        pack_sprite_atlases(resources)
        if name == 'shovey-island' and app.get('private'):
            from island_campaign import stage_assets
            stage_assets(resources)
        locales = resources / 'locales'
        locales.mkdir(exist_ok=True)
        translations = {}
        for locale in sorted((ROOT / descriptor['locales']).glob('*.txt')):
            blocks, values = [], {}
            for block in locale.read_text().split('---\n'):
                lines = block.splitlines()
                heading = next((line for line in lines if line), '')
                if heading.startswith('[' + descriptor['locale_prefix']):
                    body = '\n'.join(lines[lines.index(heading) + 1:]).rstrip()
                    blocks.append(heading + '\n' + body + '\n---\n')
                    values[heading[1:-1]] = body
            (locales / locale.name).write_text(''.join(blocks))
            translations[locale.stem] = values
        # Text also lives in the game itself, for hosts that only know their
        # own locale files.
        generated = OUT / 'game-generated' / name
        generated.mkdir(parents=True, exist_ok=True)
        shared = share_resources(app, apps, resources, staged_root)
        (games / (name + '-resources.json')).write_text(json.dumps(shared, indent=2) + '\n')
        if shared['dependencies']:
            # A base-art update must also invalidate cached editor images.
            required = shared | {'sha256': {identifier: digest(games / (by_id[identifier]['descriptor']['name'] + '.zx'))
                                            for identifier in shared['dependencies']}}
            (resources / 'requirements.json').write_text(json.dumps(required, sort_keys=True) + '\n')
        code = translation_code(translations)
        prepared_levels = generated / 'levels.zi'
        if prepared_levels.exists() and prepared_levels.read_bytes() != (ROOT / 'src/levels.zi').read_bytes():
            raise ValueError(f'{prepared_levels}: generated campaign differs from src/levels.zi')
        compiler_generated = generated / 'modules'
        shutil.rmtree(compiler_generated, ignore_errors=True)
        compiler_generated.mkdir()
        (generated / 'translations.zi').write_text(code)
        (compiler_generated / 'translations.zi').write_text(code)
        bundle = games / (name + '.zx')
        source = ROOT / descriptor['source']
        run([ziran(), 'bundle', '--project', *lock(), '--root', ROOT / 'src',
             '--module-path', compiler_generated, '--module-path', ROOT / 'src/editor', '--module-path', ROOT / 'src/solver',
             *(['--module-path', source.parent] if app.get('private') else []),
             *[flag for define in defines for flag in ('--define', define)],
             '--define', 'KRYON_HOSTED_UI', '--asset-dir', 'assets=' + str(staged / 'assets'),
             '--entry', descriptor['entry'], '-o', bundle, source], cwd=ROOT)
        print(f'built {bundle.relative_to(ROOT)} ({bundle.stat().st_size // 1024} KiB)')


# Full-resolution title covers and small library previews.

PREVIEW_LONGEST, COVER_LONGEST, LOGO_LONGEST, COVER_QUALITY = 480, 1600, 1200, 94


def cover_art(apps):
    """(folder, copy name, key, source bytes) for the supplied games' covers and previews."""
    for app in apps:
        name = app['descriptor']['name']
        folder = PRIVATE_COVERS if app['private'] else COVERS
        yield folder, name, 'preview', (ROOT / app['descriptor']['preview']).read_bytes()
        for key in ('portrait', 'landscape', 'logo'):
            if app['cover'] and key in app['cover']:
                yield folder, name, key, (ROOT / app['cover'][key]).read_bytes()


def small_copy(data, key):
    """(bytes, suffix): opaque cover art as a JPEG, logos and previews as PNG."""
    from PIL import Image
    image = Image.open(io.BytesIO(data))
    image.load()
    longest = PREVIEW_LONGEST if key == 'preview' else LOGO_LONGEST if key == 'logo' else COVER_LONGEST
    scale = min(1.0, longest / max(image.size))
    # Enhanced PNGs may carry an entirely opaque alpha channel. They are
    # still photographs: avoid packing several full-size lossless copies.
    alpha = ('A' in image.getbands() or 'transparency' in image.info) and \
        image.convert('RGBA').getchannel('A').getextrema()[0] < 255
    photo = key in ('portrait', 'landscape') and not alpha
    if scale == 1.0 and key != 'preview' and not photo:
        return data, '.png'
    image = image.convert('RGBA' if alpha else 'RGB')
    if scale < 1.0:
        image = image.resize((max(1, round(image.width * scale)), max(1, round(image.height * scale))),
                             Image.Resampling.LANCZOS)
    if key == 'preview':
        if alpha:
            image = image.quantize(256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
        else:
            image = image.quantize(256, dither=Image.Dither.FLOYDSTEINBERG)
    output = io.BytesIO()
    if photo:
        image.save(output, 'JPEG', quality=COVER_QUALITY, subsampling=0, optimize=True, progressive=True)
        return output.getvalue(), '.jpg'
    image.save(output, 'PNG', optimize=True)
    return output.getvalue(), '.png'


def covers():
    """Remake the committed copies. The collection packs them as they are, so
    its bytes never depend on the local image library."""
    # Keep artwork for declared titles when their catalog entries are disabled.
    _, apps = declared_apps(include_disabled=True)
    art = list(cover_art(apps))
    for folder in sorted({item[0] for item in art}):
        folder.mkdir(parents=True, exist_ok=True)
        sources, written = {}, set()
        for _, name, key, data in (item for item in art if item[0] == folder):
            contents, suffix = small_copy(data, key)
            (folder / f'{name}-{key}{suffix}').write_bytes(contents)
            written.add(f'{name}-{key}{suffix}')
            sources[f'{name}-{key}'] = {'source_sha256': hashlib.sha256(data).hexdigest()}
        for stale in [*folder.glob('*.png'), *folder.glob('*.jpg')]:
            if stale.name not in written:
                stale.unlink()
        (folder / 'sources.json').write_text(json.dumps(dict(sorted(sources.items())), indent=2) + '\n')
        print(f'{len(sources)} cover copies in {folder.relative_to(ROOT)}')


def cover_copy(name, key, source, folder=COVERS):
    """(bytes, suffix) of the committed copy, which must be of the current art."""
    sources = json.loads((folder / 'sources.json').read_text())
    if sources.get(f'{name}-{key}', {}).get('source_sha256') != hashlib.sha256(source).hexdigest():
        raise SystemExit(f'{name} {key} art changed; run python3 scripts/player.py covers')
    for suffix in ('.png', '.jpg'):
        if (folder / f'{name}-{key}{suffix}').is_file():
            return (folder / f'{name}-{key}{suffix}').read_bytes(), suffix
    raise SystemExit(f'{name} {key} has no copy; run python3 scripts/player.py covers')


# The collection.

def build_controller():
    """The shared Apps controller from the locked Apps package, accepted only
    with the digest this package trusts."""
    apps = package('apps')
    output = OUT / 'apps-ui'
    run([sys.executable, apps / 'scripts/build-ui.py', '--output', output,
         '--project', ROOT, '--compiler', ziran()], cwd=ROOT)
    controller = output / 'apps.zx'
    trusted = CONTROLLER_SHA256.read_text().strip()
    actual = digest(controller)
    if actual != trusted:
        raise SystemExit(f'The Apps controller differs from {CONTROLLER_SHA256.relative_to(ROOT)}: '
                         f'{actual} != {trusted}. Review the Apps update, then record its digest there.')
    return controller, actual


def build_entity():
    """The dependency owns its Profile bundle and embedded assets."""
    profile = build_artifacts.request('entity:native-profile', 'linux-x86_64-gnu', ziran=ziran())
    OUT.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(profile.output('entity.zx'), OUT / 'entity.zx')
    shutil.copyfile(profile.output('font.ttf'), OUT / 'font.ttf')


def stage_shop_assets(assets):
    """Stage the existing art and translations used by native cover actions."""
    total = 0
    shop_art = assets / 'shovey/shop'
    shop_art.mkdir(parents=True, exist_ok=True)
    for name in ('stall', 'chest-closed', 'chest-open', 'book', 'profile-96', 'trophy', 'coins', 'dew'):
        source = ROOT / 'assets/shovey/shop' / (name + '.png')
        shutil.copyfile(source, shop_art / source.name)
        total += source.stat().st_size
    for skin in range(1, 8):
        source = ROOT / 'assets/shovey/shop' / f'profile-skin-{skin}-96.png'
        shutil.copyfile(source, shop_art / source.name)
        total += source.stat().st_size
    locale_art = assets / 'shovey/locales'
    locale_art.mkdir(parents=True, exist_ok=True)
    for source in sorted((ROOT / 'src/locales').glob('*.txt')):
        shutil.copyfile(source, locale_art / source.name)
        total += source.stat().st_size
    return total


def standalone_bundle(app):
    """Only reviewed compiled bytes may enter the standalone distribution."""
    descriptor = app['descriptor']
    source = Path(os.environ.get('SHOVEY_ISLAND_BUNDLE', ROOT / 'packaging/compiled' / app['standalone_bundle']))
    if not source.is_file():
        raise SystemExit('Standalone requires the compiled Island input: set SHOVEY_ISLAND_BUNDLE')
    if source.stat().st_size != descriptor['bytes'] or digest(source) != descriptor['sha256']:
        raise SystemExit('Standalone Island input differs from packaging/island.json')
    with source.open('rb') as stream:
        if stream.read(4) != b'ZX\0\0':
            raise SystemExit('Standalone Island input is not compiled ZX')
    # Revisions 26 and 27 held semantic IR; the runtime refuses them by name.
    revision = zx_revision(source)
    if revision in (26, 27):
        raise SystemExit('Standalone Island input is legacy ZX: it holds semantic IR; rebuild it with zi2zx')
    # The reviewed ledger pins the ZX revision its hosts run; the packaged
    # binary must be that exact format, not merely one the runtime might take.
    ledger = json.loads((ROOT / 'packaging/island-versions.json').read_text())
    component = ledger.get('node_apps', {}).get('shovey-island', {})
    pinned = component.get('zx_revision', ledger.get('zx_revision'))
    if pinned is not None and revision != pinned:
        raise SystemExit(f'Standalone Island input is ZX revision {revision}, but the reviewed ledger pins {pinned}; rebuild it with the pinned zi2zx')
    return source


def collection(include_island=True, web=False):
    version = release()
    declaration, apps = declared_apps()
    if declaration['id'] != COLLECTION_ID:
        raise SystemExit('apps.json must keep the collection identity ' + COLLECTION_ID)
    OUT.mkdir(parents=True, exist_ok=True)
    included = {app['descriptor']['id']: standalone_bundle(app) for app in apps
                if include_island and app.get('standalone_bundle')}
    build_games(apps)
    controller, controller_digest = build_controller()
    staging = OUT / 'collection'
    if staging.exists():
        shutil.rmtree(staging)
    assets = staging / 'assets'
    (assets / 'apps').mkdir(parents=True)
    shutil.copyfile(controller, assets / 'apps/apps.zx')
    children, total = [], controller.stat().st_size
    local_bundles = {}
    for app in apps:
        descriptor = app['descriptor']
        name = descriptor['name']
        external = app.get('external', False)
        bundle = b'' if external else (OUT / 'games' / (name + '.zx')).read_bytes()
        covers_folder = PRIVATE_COVERS if app['private'] else COVERS
        preview, preview_suffix = cover_copy(name, 'preview', (ROOT / descriptor['preview']).read_bytes(), covers_folder)
        copies = [(preview, f'arcade/previews/{name}{preview_suffix}')]
        if descriptor['id'] in included:
            target = assets / 'paid' / app['standalone_bundle']
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(included[descriptor['id']], target)
            total += target.stat().st_size
        if not external:
            if not web:
                local_bundles[descriptor['id']] = f'games/{name}.zx'
            else:
                copies.append((bundle, f'arcade/games/{name}.zx'))
        child = dict(id=descriptor['id'], title=descriptor['title'], bundle=f'assets/arcade/games/{name}.zx',
                     protocol='node/2', expected_id=name,
                     version=descriptor['version'] if external else edition_version(app['manifest']),
                     sha256=descriptor['sha256'] if external else hashlib.sha256(bundle).hexdigest(),
                     bytes=descriptor['bytes'] if external else len(bundle),
                     preview=f'assets/arcade/previews/{name}{preview_suffix}',
                     icon=f'assets/arcade/previews/{name}{preview_suffix}')
        if external:
            child['package_id'] = descriptor['package_id']
        if app['shared_records']:
            child['shared_records'] = app['shared_records']
        if app['requires']:
            shared = json.loads((OUT / 'games' / (name + '-resources.json')).read_text())
            child['dependencies'] = shared['dependencies']
            if shared['resources']:
                child['resources'] = shared['resources']
        if app['cover']:
            packed = {key: app['cover'][key] for key in ('caption', 'action') if key in app['cover']}
            for key in ('portrait', 'landscape', 'logo'):
                if key in app['cover']:
                    contents, suffix = cover_copy(name, key, (ROOT / app['cover'][key]).read_bytes(), covers_folder)
                    packed[key] = f'assets/arcade/covers/{name}-{key}{suffix}'
                    copies.append((contents, f'arcade/covers/{name}-{key}{suffix}'))
            child['cover'] = packed
        for contents, relative in copies:
            target = assets / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents)
            total += len(contents)
        children.append(child)
    if total > MAX_PAYLOAD_BYTES:
        raise SystemExit("Shovey's collection exceeds the host's payload limit")
    catalog = dict(schema=1, id=COLLECTION_ID, title=declaration['title'], harness='assets/apps/apps.zx',
                   children=children)
    (assets / 'apps/catalog.json').write_text(json.dumps(catalog, indent=2) + '\n')
    total += stage_shop_assets(assets)
    if total > MAX_PAYLOAD_BYTES:
        raise SystemExit("Shovey's collection exceeds the host's payload limit")
    payload = OUT / 'shovey.zx'
    run([ziran(), 'bundle', '--project', *lock(), '--root', ROOT / 'src', '--entry', 'player_collection:Main',
         '--asset-dir', 'assets=' + str(assets), '-o', payload, ROOT / 'src/player_collection.zi'], cwd=ROOT)
    if children[0]['version'] != version['version']:
        raise SystemExit('Classic is the collection; its changelog must name this release')
    receipt = dict(id=COLLECTION_ID, version=version['version'], sha256=digest(payload),
                   apps_sha256=controller_digest, children=children, source_mode='project',
                   island_bundled=bool(included))
    if local_bundles:
        receipt['local_bundles'] = local_bundles
    (OUT / 'shovey.json').write_text(json.dumps(receipt, indent=2) + '\n')
    build_entity()
    print(f'Shovey {version["version"]} collection: {payload.relative_to(ROOT)}')


def checked_collection(island=True):
    """The built collection, its receipt and Profile, after checking they match.
    Disabled campaigns are absent from every edition."""
    receipt = json.loads((OUT / 'shovey.json').read_text())
    if receipt['sha256'] != digest(OUT / 'shovey.zx') or receipt['version'] != release()['version']:
        raise SystemExit('The collection changed; run python3 scripts/player.py collection')
    island_enabled = any(app['descriptor']['id'] == 'arcade.shovey-island'
                         for app in declared_apps()[1])
    if not island_enabled and any(child['id'] == 'arcade.shovey-island' for child in receipt['children']):
        raise SystemExit('Island is disabled; rebuild with python3 scripts/player.py collection')
    if island and island_enabled and not receipt.get('island_bundled'):
        raise SystemExit('Standalone requires included Island; run python3 scripts/player.py collection')
    if not island and receipt.get('island_bundled'):
        raise SystemExit('The F-Droid edition must not include Island; run python3 scripts/player.py collection --without-island')
    if not (OUT / 'entity.zx').is_file():
        raise SystemExit('The Profile is missing; run python3 scripts/player.py collection')
    if not receipt.get('local_bundles'):
        raise SystemExit('Native game payloads are missing; run python3 scripts/player.py collection')
    verify_local_bundles(OUT, receipt)
    return receipt


def verify_local_bundles(folder, receipt):
    for identity, name in receipt.get('local_bundles', {}).items():
        child = next((item for item in receipt['children'] if item['id'] == identity), None)
        if child is None or name != f"games/{child['expected_id']}.zx" or not re.fullmatch(r'games/[a-z0-9-]+\.zx', name):
            raise SystemExit('The collection has an invalid local bundle path')
        path = folder / name
        if not path.is_file() or path.stat().st_size != child['bytes'] or digest(path) != child['sha256']:
            raise SystemExit('A local game changed; run python3 scripts/player.py collection')


def stage_collection_data(folder, receipt):
    """Ship verified local payloads beside the small collection on native hosts."""
    for name in ['shovey.zx', 'shovey.json', 'entity.zx', *receipt.get('local_bundles', {}).values()]:
        target = folder / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(OUT / name, target)


def web_preload(release_folder, work, receipt):
    """Use the generic directory preload without changing signed payload bytes."""
    verify_local_bundles(release_folder, receipt)
    if not receipt.get('local_bundles'):
        return release_folder / 'shovey.zx', []
    preload = work / 'payloads'
    if preload.exists():
        shutil.rmtree(preload)
    for name in ['shovey.zx', *receipt['local_bundles'].values()]:
        target = preload / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(release_folder / name, target)
    return preload, [release_folder / name for name in receipt['local_bundles'].values()]


# Native hosts.

def link_host(compiler, flags, sources, libraries, output, *, env=None):
    """Reuse unchanged C units with ccache; always link the current inputs.

    ccache tracks compiler contents, flags and headers, including changes
    between production and private test hosts. Without it, keep the normal
    single-command build so no new tool is required by downstream builders.
    """
    env = dict(environment() if env is None else env)
    cache = shutil.which('ccache', path=env.get('PATH'))
    if cache is None:
        run([compiler, *flags, *sources, *libraries, '-o', output], env=env)
        return
    cache_env = dict(env,
        CCACHE_BASEDIR=str(ROOT), CCACHE_COMPILERCHECK='content',
        CCACHE_DIR=str(Path(env.get('XDG_CACHE_HOME', str(Path.home() / '.cache'))) / 'shovey-ccache'),
        CCACHE_MAXSIZE='512M')
    objects = []
    for source in sources:
        obj = output.parent / 'objects' / source.relative_to(output.parent).with_suffix('.o')
        obj.parent.mkdir(parents=True, exist_ok=True)
        run([cache, compiler, *flags, '-c', source, '-o', obj], env=cache_env)
        objects.append(obj)
    run([compiler, *flags, *objects, *libraries, '-o', output], env=env)
    print(f'Linked {output.name} with compiler reuse enabled ({len(objects)} C units)')


def startup_art(output):
    """Sharp title art while the desktop player's collection opens."""
    from PIL import Image
    startup = output / 'startup/shovey'
    startup.mkdir(parents=True, exist_ok=True)
    for name, edge in [('title-portrait.png', COVER_LONGEST),
                       ('title-landscape.png', COVER_LONGEST), ('logo.png', LOGO_LONGEST)]:
        with Image.open(ROOT / 'assets/shovey' / name) as original:
            image = original.convert('RGBA' if 'A' in original.getbands() else 'RGB')
            image.thumbnail((edge, edge), Image.Resampling.LANCZOS)
            image.save(startup / name, optimize=True)


def linux_host():
    """Compile the public host; collection validation and packaging stay below."""
    folder = OUT / 'linux'
    generated = folder / 'c'
    if generated.exists():
        shutil.rmtree(generated)
    run([ziran(), 'build', '--project', *lock(), '--target=c', '--define', 'PLATFORM_DESKTOP', *test_driver_defines(),
         *debug_defines(), '--entry', 'player_desktop:main', '-o', generated, 'src/player_desktop.zi'], cwd=ROOT)
    profile = build_artifacts.request('entity:native-profile', 'linux-x86_64-gnu', ziran=ziran())
    renderer = build_artifacts.renderer(build_artifacts.request('kryon:renderer-desktop', 'linux-x86_64-gnu', ziran=ziran()))
    binary = folder / 'shovey'
    temporary = folder / 'shovey.new'
    sources = sorted(generated.rglob('*.c'))
    link_host(os.environ.get('CC', 'cc'), ['-std=c11', '-O2', '-ffunction-sections', '-fdata-sections',
         '-I' + str(toolchain() / 'include'),
         *['-iquote' + str(path) for path in sorted({generated, *(p.parent for p in sources)})],
         *renderer['compile_flags'], *['-I' + path for path in renderer['include_directories']]],
         sources, ['-Wl,--gc-sections', *build_artifacts.renderer_link(renderer),
         *profile.link_flags(include_archives=False)], temporary)
    temporary.replace(binary)
    return binary


def linux():
    receipt = checked_collection()
    folder = linux_host().parent
    stage_collection_data(folder, receipt)
    startup_art(folder)
    from PIL import Image
    Image.open(ROOT / 'assets/branding/shovey-icon.png').resize((256, 256), Image.Resampling.LANCZOS).save(
        folder / 'shovey-icon.png')
    pack('linux', folder, receipt['version'])


def zx():
    receipt = checked_collection()
    folder = OUT / 'zx'
    if folder.exists():
        shutil.rmtree(folder)
    files = folder / 'files'
    files.mkdir(parents=True)
    stage_collection_data(files, receipt)
    startup_art(files)
    player = folder / ZX_PLAYER
    run([ziran(), 'bundle', '--project', *lock(), '--root', 'src', '--entry', 'player_desktop:main',
         '--define', 'PLATFORM_DESKTOP', *test_driver_defines(), *debug_defines(),
         '--native-artifact', 'entity:native-crypto', '--native-platform', 'linux-x86_64-gnu',
         '--asset-dir', f'ziran/files={files}', '-o', player, 'src/player_desktop.zi'], cwd=ROOT)
    return player


def windows_host(tools):
    """Cross-compile the public host with provider-owned foreign support."""
    folder = OUT / 'windows'
    env = environment()
    env.update(CC=shutil.which(tools + 'gcc') or tools + 'gcc',
               AR=shutil.which(tools + 'ar') or tools + 'ar')
    # Resolve support before replacing any existing Windows build output.
    profile = build_artifacts.request('entity:native-profile', 'windows-x86_64-mingw', ziran=ziran(), env=env)
    renderer = build_artifacts.renderer(build_artifacts.request('kryon:renderer-desktop-windows', 'windows-x86_64-mingw',
                                                                ziran=ziran(), env=env))
    defines = ['--define', '_WIN32', '--define', 'PLATFORM_DESKTOP', '--define', '__x86_64__', *test_driver_defines(), *debug_defines()]
    target = ['--target=c', '--target-os', 'windows', '--target-cpu', 'x64']
    for name in renderer['defines']:
        defines.extend(['--define', name])
    ir, generated = folder / 'ir', folder / 'c'
    for path in (ir, generated):
        if path.exists():
            shutil.rmtree(path)
        path.mkdir(parents=True)
    run([ziran(), 'ir', '--project', *lock(), *target, *defines, '-o', ir, 'src/player_windows.zi'], cwd=ROOT)
    run([ziran(), 'build', *target, *defines, '--entry', 'player_windows:main', '--root', ir,
         '-o', generated, ir / 'player_windows.zir'], cwd=ROOT)
    # The program's icon in Explorer and the taskbar.
    from PIL import Image
    Image.open(ROOT / 'assets/branding/shovey-icon.png').convert('RGBA').save(
        folder / 'shovey.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    (folder / 'shovey.rc').write_text('1 ICON "shovey.ico"\n')
    tool_env = {**env, 'PATH': str(Path(env['CC']).parent) + os.pathsep + env['PATH']}
    run([tools + 'windres', '-O', 'coff', '-o', 'shovey-resource.o', 'shovey.rc'], cwd=folder, env=tool_env)
    program = folder / 'shovey.exe'
    temporary = folder / 'shovey.new.exe'
    includes = ['-I' + str(toolchain() / 'include'),
                *['-I' + path for path in renderer['include_directories']]]
    for path in sorted({generated, *(item for item in generated.rglob('*') if item.is_dir())}):
        includes += ['-iquote', str(path)]
    link_host(tools + 'gcc', ['-std=c11', '-O2', '-ffunction-sections', '-fdata-sections', *includes,
         *renderer['compile_flags']], sorted(generated.rglob('*.c')), [folder / 'shovey-resource.o',
         '-Wl,--gc-sections', '-static', '-static-libgcc', '-mwindows',
         *build_artifacts.renderer_link(renderer), *profile.link_flags(include_archives=False)], temporary, env=tool_env)
    run([tools + 'strip', temporary], env=tool_env)
    temporary.replace(program)
    font = folder / 'kryon-font.ttf'
    shutil.copyfile(renderer['resources']['font'], font.with_suffix('.ttf.new'))
    font.with_suffix('.ttf.new').replace(font)
    # The desktop renderer supplies its DLLs, font configuration and licenses.
    # Keep their shipped paths explicit so packaging cannot collect stale output.
    runtime = folder / 'runtime'
    if runtime.exists():
        shutil.rmtree(runtime)
    runtime.mkdir()
    with tarfile.open(renderer['runtime_archive']) as archive:
        archive.extractall(runtime, filter='data')
    runtime_files = []
    for source in sorted(runtime.rglob('*')):
        if not source.is_file():
            continue
        relative = source.relative_to(runtime)
        if relative.parts[0] == 'bin':
            relative = Path(*relative.parts[1:])
        target = folder / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        # Preserve DLLs and data already mapped by a running Windows player.
        staged = target.with_name(target.name + '.new')
        shutil.copyfile(source, staged)
        staged.replace(target)
        runtime_files.append(relative.as_posix())
    (folder / 'runtime-files.json').write_text(json.dumps(runtime_files) + '\n')
    return program


def windows(tools):
    receipt = checked_collection()
    folder = windows_host(tools).parent
    stage_collection_data(folder, receipt)
    pack('windows', folder, receipt['version'])


def pack(platform, folder, version):
    """The download: the player and its files in one Shovey folder."""
    stamp = int(os.environ.get('SOURCE_DATE_EPOCH') or time.time())
    DOWNLOADS.mkdir(parents=True, exist_ok=True)
    local_bundles = json.loads((folder / 'shovey.json').read_text()).get('local_bundles', {})
    if platform == 'linux':
        files = [('shovey', 0o755)] + [(name, 0o644) for name in [*LINUX_DATA, *local_bundles.values()]]
        output = DOWNLOADS / f'shovey-v{version}-linux-x86_64.tar.gz'
        temporary = output.with_suffix('.new')
        with tarfile.open(temporary, 'w:gz') as archive:
            for name, mode in files:
                contents = (folder / name).read_bytes()
                entry = tarfile.TarInfo('shovey/' + name)
                entry.size, entry.mode, entry.mtime = len(contents), mode, stamp
                archive.addfile(entry, io.BytesIO(contents))
    else:
        runtime_files = json.loads((folder / 'runtime-files.json').read_text())
        files = [('shovey.exe', 0o755)] + [(name, 0o644) for name in
            [*WINDOWS_DATA, *local_bundles.values(), *runtime_files]]
        output = DOWNLOADS / f'shovey-v{version}-windows-x86_64.zip'
        temporary = output.with_suffix('.new')
        moment = time.gmtime(max(stamp, 315532800))[:6]
        with zipfile.ZipFile(temporary, 'w', zipfile.ZIP_DEFLATED) as archive:
            for name, mode in files:
                entry = zipfile.ZipInfo('Shovey/' + name, moment)
                entry.compress_type = zipfile.ZIP_DEFLATED
                entry.external_attr = mode << 16
                archive.writestr(entry, (folder / name).read_bytes())
    temporary.replace(output)
    print(f'Shovey {version} {platform} download: {output}')


def prepare_android_project(kryon):
    """Stage the maintained native host project without packaging a collection."""
    # Kryon's scaffold makes the Gradle project and its activity from the
    # locked Kryon; Shovey's module, CMake and manifest replace its own.
    droid = ROOT / 'droid'
    activity = droid / 'app/src/main/java/xyz/waozi/shovey/ShoveyActivity.java'
    notification_receiver = droid / 'app/src/main/java/org/kryonlabs/notifications/NotificationReceiver.java'
    for generated in (activity, droid / 'app/build.gradle', droid / 'app/src/main/AndroidManifest.xml',
                      droid / 'app/src/main/cpp/CMakeLists.txt', notification_receiver):
        generated.unlink(missing_ok=True)
    run([sys.executable, kryon / 'scripts/android_scaffold.py', '--root', ROOT, '--name', 'Shovey',
         '--package', 'xyz.waozi.shovey', '--activity', 'ShoveyActivity', '--kryon', kryon], cwd=ROOT)
    packaging = ROOT / 'packaging/android'
    shutil.copyfile(packaging / 'build.gradle', droid / 'app/build.gradle')
    shutil.copyfile(packaging / 'AndroidManifest.xml', droid / 'app/src/main/AndroidManifest.xml')
    shutil.copyfile(packaging / 'CMakeLists.txt', droid / 'app/src/main/cpp/CMakeLists.txt')
    (droid / 'gradle.properties').write_text(
        'org.gradle.daemon=false\norg.gradle.parallel=false\norg.gradle.workers.max=1\n'
        'org.gradle.jvmargs=-Xmx1024m -Dfile.encoding=UTF-8\n')
    return droid


def android_test_resources(application_id, abis):
    """Start Kryon's file transport inside an explicitly instrumented debug APK."""
    resources = OUT / 'android/test-driver-resources'
    shutil.rmtree(resources, ignore_errors=True)
    if not os.environ.get('KRYON_TEST_DRIVER'):
        return
    directory = f'/data/user/0/{application_id}/files/kryon-test-driver'
    for abi in abis.split(','):
        wrapper = resources / 'lib' / abi / 'wrap.sh'
        wrapper.parent.mkdir(parents=True, exist_ok=True)
        wrapper.write_text('#!/system/bin/sh\n'
                           f'export KRYON_TEST_DRIVER={shlex.quote(directory)}\n'
                           'mkdir -p "$KRYON_TEST_DRIVER"\nexec "$@"\n')
        wrapper.chmod(0o755)


def android(mode, application_id=None, abis='arm64-v8a,armeabi-v7a', build_dir=None):
    """The APK (the normal and F-Droid edition, Google-free) or the Google
    Play edition's APK or App Bundle, on Kryon's Android host from this
    package's lock. The F-Droid edition carries no compiled Island; owners get
    it through its protected delivery."""
    receipt = checked_collection(island=mode != 'release')
    version = release()
    kryon, compiler = package('kryon'), toolchain()
    assets = OUT / 'android/assets'
    if assets.exists():
        shutil.rmtree(assets)
    assets.mkdir(parents=True)
    stage_collection_data(assets, receipt)
    # Android before 10 has no font lookup; the Windows player ships the same font.
    if not (OUT / 'font.ttf').is_file():
        build_entity()
    shutil.copyfile(OUT / 'font.ttf', assets / 'kryon-font.ttf')
    droid = prepare_android_project(kryon)
    android_test_resources(application_id or 'xyz.waozi.shovey', abis)
    sdk = Path(os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME') or Path.home() / 'Android/Sdk')
    env = environment()
    env.update(ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk))
    task = {'debug': 'assembleDebug', 'release': 'assembleRelease', 'gplay': 'assembleRelease',
            'bundle': 'bundleRelease'}[mode]
    command = ['sh', droid / 'gradlew', '-p', droid, '--no-daemon', '--max-workers=1', '-Papp.abis=' + abis,
               '-Pkryon.dir=' + str(kryon), '-Pziran.dir=' + str(compiler),
               '-Pandroid.aapt2FromMavenOverride=' + str(sdk / 'build-tools/36.0.0/aapt2')]
    # Kryon's Google Play edition adds Play Billing, so Dew is bought through
    # Play; only it may carry a Google library.
    if mode in ('gplay', 'bundle'):
        command += ['-Papp.edition=gplay', '-Pandroid.useAndroidX=true']
    if application_id:
        command.append('-Papp.id=' + application_id)
    if build_dir:
        command.append('-Papp.outputDir=' + str(Path(build_dir).resolve()))
    run([*command, task], cwd=ROOT, env=env)
    app_output = Path(build_dir).resolve() if build_dir else droid / 'app/build'
    folder = OUT / 'android'
    test = '-test' if application_id else ''
    if mode == 'bundle':
        output = folder / f'shovey{test}-unsigned.aab'
        shutil.copyfile(app_output / 'outputs/bundle/release/app-release.aab', output)
    elif mode in ('release', 'gplay'):
        edition = '-gplay' if mode == 'gplay' else ''
        output = folder / f'shovey{test}{edition}-unsigned.apk'
        shutil.copyfile(app_output / 'outputs/apk/release/app-release-unsigned.apk', output)
    else:
        output = folder / f'shovey{test}.apk'
        shutil.copyfile(app_output / 'outputs/apk/debug/app-debug.apk', output)
    print(f'Shovey {version["version"]} ({version["version_code"]}) for Android, '
          f'collection {receipt["sha256"][:12]}: {output}')


# The website.

def site(release_folder, output):
    """shovey.xyz: a released download's own shovey.zx, shovey.json and
    entity.zx, unchanged, in the player compiled for the browser. Their
    programs are compiled into the page; the page still opens those bytes."""
    release_folder = release_folder.resolve()
    bundle = release_folder / 'shovey.zx'
    receipt = json.loads((release_folder / 'shovey.json').read_text())
    if receipt.get('id') != COLLECTION_ID or digest(bundle) != receipt.get('sha256'):
        raise SystemExit('The release does not match its shovey.json')
    profile = release_folder / 'entity.zx'
    # The player reads the receipt into a 4 KiB buffer.
    text = json.dumps(receipt, separators=(',', ':'))
    if len(text.encode()) >= 4096:
        raise SystemExit('The receipt exceeds the player buffer')
    work = OUT / 'web'
    work.mkdir(parents=True, exist_ok=True)
    env = environment()
    env['ZIRAN'] = str(toolchain() / 'build/bin/ziran')
    preload, linked = web_preload(release_folder, work, receipt)
    run([sys.executable, package('entity') / 'scripts/build-web.py', '--bundle', preload, '--profile', profile,
         '--output', work / 'runtime.html', '--linked', bundle, '--linked', profile,
         *[part for source in linked for part in ('--linked', source)],
         '--entry', 'player_web:main', '--source', 'src/player_web.zi'], cwd=ROOT, env=env)
    output = output.resolve()
    if output.exists():
        shutil.rmtree(output)
    shutil.copytree(ROOT / 'site', output)
    shutil.copyfile(ROOT / 'src/web/privacy.html', output / 'privacy.html')
    shutil.copyfile(ROOT / 'assets/branding/shovey-social.png', output / 'og.png')
    page_pictures(output)
    for name in ('runtime.js', 'runtime.wasm', 'runtime.data'):
        shutil.copyfile(work / name, output / name)
    (output / 'arcade.json').write_text(text)
    # One cache key for the runtime, its data and the collection it opens.
    page = output / 'index.html'
    html = page.read_text()
    revision = hashlib.sha256()
    for name in ('runtime.js', 'runtime.wasm', 'runtime.data', 'arcade.json'):
        revision.update(name.encode() + b'\0')
        revision.update((output / name).read_bytes())
    page.write_text(html.replace('__ARCADE_ASSET_REVISION__', revision.hexdigest()))
    source = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    (output / 'build.json').write_text(json.dumps({'source_revision': source, 'version': receipt['version'],
                                                   'assets_sha256': revision.hexdigest()}) + '\n')
    run([sys.executable, ROOT / 'scripts/prepare-pages.py', output], cwd=ROOT)
    print(f'shovey.xyz runs the released Shovey {receipt["version"]} in {output}')


# The loading screen's artwork: (published name, source, longest edge).
PAGE_PICTURES = [
    ('icon.png', 'assets/branding/shovey-icon.png', 512),
    ('icon-192.png', 'assets/branding/shovey-icon.png', 192),
    ('logo.png', 'assets/shovey/logo.png', LOGO_LONGEST),
    ('title-landscape.jpg', 'assets/shovey/title-landscape.png', COVER_LONGEST),
    ('title-portrait.jpg', 'assets/shovey/title-portrait.png', COVER_LONGEST),
]


def page_pictures(output):
    from PIL import Image
    output.mkdir(parents=True, exist_ok=True)
    for name, source, longest in PAGE_PICTURES:
        target = output / name
        with Image.open(ROOT / source) as image:
            image.load()
            alpha = 'A' in image.getbands()
            image = image.convert('RGBA' if alpha else 'RGB')
            scale = min(1.0, longest / max(image.size))
            if scale < 1.0:
                image = image.resize((round(image.width * scale), round(image.height * scale)),
                                     Image.Resampling.LANCZOS)
            if target.suffix == '.jpg':
                image = image.convert('RGB')
                image.save(target, 'JPEG', quality=COVER_QUALITY, subsampling=0, optimize=True, progressive=True)
            else:
                image.save(target, 'PNG', optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('covers')
    collection_parser = commands.add_parser('collection')
    collection_parser.add_argument('--web', action='store_true', help='browser collection with protected Island delivery')
    collection_parser.add_argument('--without-island', action='store_true',
                                   help='the F-Droid edition: no compiled Island, protected Island delivery')
    island = commands.add_parser('island-package', help='build private compiled Island separately')
    island.add_argument('--record', action='store_true', help='record its reviewed digest/size in the public descriptor')
    commands.add_parser('linux')
    commands.add_parser('zx')
    win = commands.add_parser('windows')
    win.add_argument('--tools', default='x86_64-w64-mingw32-', help='the MinGW tool prefix')
    droid = commands.add_parser('android')
    kind = droid.add_mutually_exclusive_group()
    kind.add_argument('--release', action='store_true', help='the unsigned release APK for the signer')
    kind.add_argument('--gplay', action='store_true', help="the Google Play edition's unsigned release APK")
    kind.add_argument('--bundle', action='store_true', help="the Google Play edition's unsigned App Bundle")
    droid.add_argument('--application-id', help='an isolated package for device tests')
    droid.add_argument('--abis', default='arm64-v8a,armeabi-v7a')
    droid.add_argument('--build-dir', help='separate Gradle and CMake output for verification')
    web = commands.add_parser('site')
    web.add_argument('--release', type=Path, required=True,
                     help="an unpacked release folder: its shovey.zx, shovey.json and entity.zx")
    web.add_argument('--output', type=Path, default=ROOT / 'build/web-site')
    pictures = commands.add_parser('pictures', help="only the loading screen's small pictures (make web)")
    pictures.add_argument('output', type=Path)
    args = parser.parse_args()
    if args.command == 'covers':
        covers()
    elif args.command == 'collection':
        collection(include_island=not (args.web or args.without_island), web=args.web)
    elif args.command == 'island-package':
        island_package(args.record)
    elif args.command == 'linux':
        linux()
    elif args.command == 'zx':
        zx()
    elif args.command == 'windows':
        windows(args.tools)
    elif args.command == 'android':
        android('bundle' if args.bundle else 'gplay' if args.gplay else 'release' if args.release else 'debug',
                args.application_id, args.abis, args.build_dir)
    elif args.command == 'site':
        site(args.release, args.output)
    else:
        page_pictures(args.output)


if __name__ == '__main__':
    main()
