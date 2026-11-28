"""Run the unpacked Windows download of standalone Shovey under Wine on a
private display: the title screen, Classic, sound, a saved move, Back, and the
saved game after a restart."""
import argparse
import contextlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from world_map_test_support import assert_fullscreen_map, start_map_destination, wait_gameplay




LEVEL_UPDATES = 'Download new levels when they come out?'

def answer_cover_question(driver, profile):
    """Shovey asks once on its covers whether games
    download new levels; tests keep the levels they ship with. The question
    shows in the covers' first frame."""
    driver.wait(key=49224, role='button', timeout=60)
    # The question follows the collection's records, which can load a frame
    # after Play first appears; let the covers settle before looking.
    driver.wait_idle(frames=4)
    if driver.find(label=LEVEL_UPDATES, role='text'):
        reply = driver.press(label='Not now', role='button')
        try:
            driver.wait_gone(label=LEVEL_UPDATES, role='text')
        except AssertionError:
            try:
                nodes = driver.tree()
                settings = profile / 'games/arcade.shovey-player/records'
                detail = {'press': reply, 'nodes': [node for node in nodes
                          if node.get('label') in (LEVEL_UPDATES, 'Not now', 'Download')],
                          'settings_directory_exists': settings.is_dir(),
                          'settings_files': [{'name': name, 'exists': (settings / name).exists(),
                                              'bytes': (settings / name).stat().st_size if (settings / name).is_file() else None}
                                             for name in ('.lock', 'level-updates', 'level-updates.new')]}
                (driver.directory.parent / 'prompt-failure.json').write_text(json.dumps(detail, indent=2) + '\n')
                print('Windows prompt diagnostics:', json.dumps(detail))
            except Exception as error:
                print('Windows prompt diagnostics unavailable:', type(error).__name__, str(error)[:200])
            raise
        assert (profile / 'games/arcade.shovey-player/records/level-updates').read_text() == 'off'



def answer_level_updates(driver, timeout=20):
    """An installed Shovey first asks once whether to download new levels;
    tests keep the levels it ships with. Returns once a level takes input
    or asks how to move."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if driver.find(label=LEVEL_UPDATES, role='text'):
            driver.press(label='Not now', role='button')
            driver.wait_gone(label=LEVEL_UPDATES, role='text')
            return
        if driver.find(label='How do you want to move?', role='text') or driver.find(label='Restart', role='button'):
            return
        time.sleep(0.05)

def wait_level_one(driver, classic_levels):
    """Level 1 of the campaign, started from the world map when it opens
    first. The game screen no longer shows the campaign's length, so this
    no longer compares it with classic_levels."""
    deadline = time.monotonic() + 60
    while not driver.find(label='Restart', role='button', visible=True):
        if driver.find(label=LEVEL_UPDATES, role='text'):
            # A slow start under Wine can raise the covers' question after
            # Play was pressed; it takes all input, so answer and press again.
            driver.press(label='Not now', role='button')
            driver.wait_gone(label=LEVEL_UPDATES, role='text')
            if not driver.find(key=20105, visible=True) and driver.find(key=49222, role='button', visible=True):
                driver.press(key=49222, role='button')
        elif driver.find(key=20105, visible=True):
            assert_fullscreen_map(driver)
            start_map_destination(driver, 1)
            break
        if time.monotonic() >= deadline:
            raise driver._failure('Neither map nor level opened')
        time.sleep(.05)
    wait_gameplay(driver)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--program', type=Path, required=True, help='shovey.exe in the unpacked download')
    parser.add_argument('--inbe-source', type=Path, required=True)
    args = parser.parse_args()
    assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
    root = Path(__file__).resolve().parents[1]
    output = root / 'build/shovey-windows-ui-test'
    shutil.rmtree(output, ignore_errors=True)
    output.mkdir(parents=True)
    classic_levels = len(json.loads((root / 'levels/approved.json').read_text())['levels'])
    sys.path.insert(0, str(args.inbe_source / 'tests'))
    from ui_driver import UiDriver
    driver = UiDriver(output / 'driver')
    environment = {**os.environ, 'WINEDEBUG': '-all', 'LANG': 'en_US.UTF-8',
                   'SDL_AUDIODRIVER': 'dummy'}
    prefix = Path(environment.setdefault('WINEPREFIX', str(output / 'prefix')))
    subprocess.run(['wineboot', '--init'], env=environment, check=True)
    # Wine reports Unix mount points as reparse points, which private storage
    # refuses as links, so saves live on the prefix's own drive C:. The
    # driver's files cross through Z:, Wine's view of the Unix root.
    saves = prefix / 'drive_c/shovey-windows-ui-test'
    shutil.rmtree(saves, ignore_errors=True)
    profile = saves / 'profile'
    profile.mkdir(parents=True)
    environment.update(ARCADE_DATA='C:/shovey-windows-ui-test/profile', ENTITY_DATA='C:/shovey-windows-ui-test/entity',
                       KRYON_TEST_DRIVER='Z:' + str(driver.directory.resolve()))
    program = args.program.resolve()

    @contextlib.contextmanager
    def application(name):
        log_path = output / (name + '.log')
        with log_path.open('w') as log:
            child = subprocess.Popen(['wine', str(program)], cwd=program.parent, env=environment,
                                     stdout=log, stderr=subprocess.STDOUT)
            driver.attach(child, log_path)
            try:
                # A new Wine prefix takes a while before the first frame, so
                # the first reply may come long after the usual 15 seconds.
                driver.send('status', timeout=180)
                driver.wait(timeout=180, key=49224, role='button')
                yield child
            finally:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=30)
                subprocess.run(['wineserver', '-k'], env=environment, check=False)

    def move_until_saved(record):
        before = record.read_bytes() if record.exists() else b''
        for key in ('left', 'up', 'right', 'down'):
            driver.key(key)
            deadline = time.monotonic() + 3
            while time.monotonic() < deadline:
                if record.exists() and record.read_bytes() != before:
                    return record.read_bytes()
                time.sleep(.05)
        raise AssertionError(f'No move was saved to {record}')

    # Movement and unfinished boards stay in the game's device-only record.
    classic = profile / 'games/arcade.shovey/records/local.campaign'
    account_progress = profile / 'entity/records/local/game-progress/fd65a3d7ac3d5ceb2d4d96cc5224a740.json'
    with application('play'):
        answer_cover_question(driver, profile)
        driver.press(key=49222, role='button')
        wait_level_one(driver, classic_levels)
        # The first level asks how to move; until then it takes every key.
        answer_level_updates(driver)
        driver.press(label='Swipe and tap')
        driver.wait_gone(label='How do you want to move?', role='text')
        driver.wait(label='Got it', role='button')
        driver.press(label='Got it', role='button')
        driver.wait_gone(label='Got it', role='button')
        # Entering play may save the untouched campaign; a fresh profile may
        # have no record until the first move.
        deadline = time.monotonic() + 10
        while not classic.exists() and time.monotonic() < deadline:
            time.sleep(.05)
        fresh = classic.read_bytes() if classic.exists() else b''
        driver.press(key=20907, role='button')
        driver.press(label='Mute', role='button')
        driver.wait(label='Unmute', role='button')
        assert (profile / 'games/arcade.shovey-player/records/sound').read_text() == 'muted'
        driver.press(label='Unmute', role='button')
        driver.wait(label='Mute', role='button')
        assert (profile / 'games/arcade.shovey-player/records/sound').read_text() == 'on'
        driver.press(key=20704, role='button')
        driver.wait_gone(key=20704, role='button')
        assert move_until_saved(classic) != fresh
        assert not account_progress.exists(), 'Movement wrote an account progress record'
        driver.key('escape')
        driver.wait(key=49222, role='button')
    with application('restart'):
        answer_cover_question(driver, profile)
        driver.press(key=49222, role='button')
        wait_level_one(driver, classic_levels)
        assert classic.read_bytes() != fresh, 'The move was lost across a restart'
        assert not account_progress.exists(), 'Restart published an unfinished board'
    print('Windows Shovey under Wine: title, Classic, sound, saved move, Back and restart passed')


if __name__ == '__main__':
    main()
