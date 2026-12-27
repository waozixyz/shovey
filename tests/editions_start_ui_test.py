#!/usr/bin/env python3
"""Start every edition and require a drawn title that is still there 20 seconds later.

Without arguments the three entry files run from source. ENTRY=PACKAGE runs the
game file inside a built APK or bundle, for example main-fdroid.lua=shovey.apk."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import time
from zipfile import ZipFile

from PIL import ImageStat
from native_player_ui import ROOT, Window, until

SECONDS = 20


def ziran(*command, env=None):
    subprocess.run([ROOT / 'scripts/ziran.sh', *command], cwd=ROOT, check=True, env=env, stdout=subprocess.DEVNULL)


def launcher(entry, package, directory):
    """A program that starts this edition: Window runs exactly one file."""
    program = directory / 'start'
    if package:
        game = directory / 'game'
        with ZipFile(package) as archive:
            image, = (name for name in archive.namelist() if name.endswith('assets/app.zx'))
            folder = image.removesuffix('app.zx')
            (directory / 'app.zx').write_bytes(archive.read(image))
            ziran('package', directory / 'app.zx', '--sdk-from', ROOT / entry, '-o', game)
            # The game reads the package's own levels and pictures beside the image.
            for name in archive.namelist():
                if name.startswith(folder) and name != image and not name.endswith('/'):
                    target = game / name.removeprefix(folder)
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(archive.read(name))
        command = f'"{directory}/game/ziran-run" --config "{directory}/game/launch.json" "{directory}/game/app.zx"'
    else:
        command = f'"{ROOT}/scripts/ziran.sh" run "{ROOT / entry}"'
    program.write_text(f'#!/bin/sh\nexec {command}\n')
    program.chmod(0o755)
    return program


def check_title(entry, package, directory):
    game = Window(launcher(entry, package, directory), directory / 'profile', None)
    # Source launches compile the native runtime in a cold per-edition cache.
    with game.run(startup_timeout=120 if package else 240):
        started = time.monotonic()
        until(lambda: ImageStat.Stat(game.screenshot()).stddev[0] > 12, f'{entry} never drew its title')
        time.sleep(max(0, SECONDS - (time.monotonic() - started)))
        assert ImageStat.Stat(game.screenshot()).stddev[0] > 12, f'{entry} lost its title'


def check_source(entry):
    # Locked packages must be available before private-app closes the network.
    tools = Path(os.environ.get('ZIRAN') or ROOT.parents[1] / 'ziran/ziran/ziran').resolve().parent / 'tools'
    build = ROOT / 'build'
    build.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix='shovey-edition-', dir=build) as work:
        cache = Path(work) / 'profile/cache'
        cache.mkdir(parents=True)
        ziran('install', env=dict(os.environ, XDG_CACHE_HOME=str(cache)))
        # Preserve the SDK's native SQLite lookup before private-app replaces HOME.
        env = os.environ.copy()
        env.setdefault('SQLITE_HOME', str(Path.home() / '.local/sqlite3'))
        # Window and the game must share a display numbered at least 400.
        subprocess.run(['sh', tools / 'native-env', tools / 'private-app', '--folder', cache.parent,
                        'xvfb-run', '-a', '-n', '400', '-s', '-screen 0 1000x1000x24',
                        sys.executable, __file__, '--check-source', entry, work],
                       cwd=ROOT, env=env, check=True)


def main():
    editions = [name.partition('=')[::2] for name in sys.argv[1:]] or [
        (name, '') for name in ('main.lua', 'main-fdroid.lua', 'main-gplay.lua')]
    for entry, package in editions:
        if package:
            with TemporaryDirectory(prefix='shovey-edition-') as work:
                check_title(entry, package, Path(work))
        else:
            check_source(entry)
        print(f'{entry}: drawn title, still running after {SECONDS} seconds' + (f' ({package})' if package else ''))


if __name__ == '__main__':
    if sys.argv[1:2] == ['--check-source']:
        check_title(sys.argv[2], '', Path(sys.argv[3]))
    else:
        main()
