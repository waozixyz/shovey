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


def ziran(*command):
    subprocess.run([ROOT / 'scripts/ziran.sh', *command], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)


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
        ziran('build', ROOT / entry, '--target', 'zx01', '-o', directory / 'warm.zx')
        # The game's own cache folder is empty; the compiler needs the installed packages.
        cache = os.environ.get('XDG_CACHE_HOME') or Path.home() / '.cache'
        command = f'env XDG_CACHE_HOME="{cache}" "{ROOT}/scripts/ziran.sh" run "{ROOT / entry}"'
    program.write_text(f'#!/bin/sh\nexec {command}\n')
    program.chmod(0o755)
    return program


def main():
    editions = [name.partition('=')[::2] for name in sys.argv[1:]] or [
        (name, '') for name in ('main.lua', 'main-fdroid.lua', 'main-gplay.lua')]
    for entry, package in editions:
        with TemporaryDirectory(prefix='shovey-edition-') as work:
            directory = Path(work)
            game = Window(launcher(entry, package, directory), directory / 'profile', None)
            with game.run():
                started = time.monotonic()
                until(lambda: ImageStat.Stat(game.screenshot()).stddev[0] > 12, f'{entry} never drew its title')
                time.sleep(max(0, SECONDS - (time.monotonic() - started)))
                assert ImageStat.Stat(game.screenshot()).stddev[0] > 12, f'{entry} lost its title'
        print(f'{entry}: drawn title, still running after {SECONDS} seconds' + (f' ({package})' if package else ''))


if __name__ == '__main__':
    main()
