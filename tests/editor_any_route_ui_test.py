"""A route found once keeps the board winnable after a play goes nowhere."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
EDITOR = Path(os.environ.get('SHOVEY_EDITOR', ROOT / 'build/shovey-level-editor'))
assert int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) >= 400
output = Path(tempfile.mkdtemp(prefix='shovey-editor-any-route-'))


def wait(predicate, message, seconds=20):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if result := predicate():
            return result
        time.sleep(.05)
    raise AssertionError(message)


class Driver:
    def __init__(self, folder):
        self.folder, self.number = folder, 0

    def command(self, verb, **fields):
        self.number += 1
        line = '\t'.join([str(self.number), verb] + [f'{name}={value}' for name, value in fields.items()])
        (self.folder / 'command.next').write_text(line + '\n')
        (self.folder / 'command.next').replace(self.folder / 'command')
        reply_path = self.folder / 'reply'
        def answered():
            if not reply_path.exists():
                return None
            reply = json.loads(reply_path.read_text())
            reply_path.unlink()
            return reply if reply.get('serial') == self.number else None
        reply = wait(answered, f'no reply to {verb}')
        assert reply.get('ok'), reply
        return reply

    def labels(self):
        return [node.get('label', '') for node in self.command('tree').get('nodes', [])]

    def showing(self, text):
        return any(text.lower() in label.lower() for label in self.labels())


with tempfile.TemporaryDirectory(prefix='profile-', dir=output) as temporary:
    profile = Path(temporary)
    drafts = profile / 'backup/editor-drafts'
    for path in (drafts, profile / 'backup/redesign', profile / 'levels', profile / 'scripts', profile / 'build/solver'):
        path.mkdir(parents=True, exist_ok=True)
    shutil.copytree(ROOT / 'assets', profile / 'assets')
    (profile / 'backup/redesign/stuck.txt').write_text(''.join(f'classic {n}\n' for n in range(3, 176)))
    (drafts / 'orientation').write_text('portrait')
    # A corridor with the ball, its pit and home, and an open row below it
    # where Shovey can wander off the route.
    cells, tiles = [12] * 240, [12] * 240
    for at in list(range(13, 18)) + list(range(25, 30)):
        cells[at], tiles[at] = 0, 0
    cells[13], cells[14], cells[17], tiles[16], tiles[17] = 10, 1, 7, 4, 77
    def rows(values):
        return [''.join(f'{n:02x}' for n in values[at:at + 12]) for at in range(0, 240, 12)]
    level = dict(number=1, cells=rows(cells), tiles=rows(tiles), decorations=rows([0] * 240), solution='')
    (profile / 'levels/classic.json').write_text(json.dumps(dict(edition='classic', width=12, height=20,
        levels=[level, dict(level, number=2)]), indent=1) + '\n')
    (profile / 'levels/approved.json').write_text('{"levels":[]}')
    for script in ('editor_check.py', 'editor_store.py', 'editor_actions.py', 'level_rules.py', 'publication_queue.py'):
        shutil.copyfile(ROOT / 'scripts' / script, profile / 'scripts' / script)
    # The board's own search finds the route; every search that continues
    # from played moves finds nothing, as after a crate pushed into a corner.
    real = ROOT / 'build/shovey-solve-classic'
    solver = profile / 'build/shovey-solve-classic'
    solver.write_text('#!/usr/bin/env python3\nimport os,sys\n'
        'args=sys.argv[1:]\n'
        'if "--prefix" in args:\n'
        ' open("continuation-seen","w").write(args[args.index("--prefix")+1])\n'
        ' print(\'stats {"solved":false,"stop":"time-limit"}\');sys.exit(0)\n'
        f'os.execv({str(real)!r},[{str(real)!r}]+args)\n')
    solver.chmod(0o755)
    driver_folder = profile / 'driver'
    driver_folder.mkdir()
    environment = os.environ | dict(SDL_VIDEODRIVER='x11', SDL_AUDIODRIVER='dummy', HARMONY_DESKTOP_RECOVERY='0', SHOVEY_EDITOR_ROOT=str(profile),
                                    KRYON_TEST_DRIVER=str(driver_folder))
    with (output / 'app.log').open('w') as log:
        child = subprocess.Popen([str(EDITOR), '1'], cwd=profile, env=environment, stdout=log, stderr=subprocess.STDOUT)
        try:
            def window_id():
                assert child.poll() is None, 'Editor exited'
                return subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)],
                                      capture_output=True, text=True).stdout.split()
            window = wait(window_id, 'Editor did not open')[0]
            assert int(subprocess.check_output(['xdotool', 'getwindowpid', window])) == child.pid
            subprocess.run(['xdotool', 'windowfocus', window], check=True)
            driver = Driver(driver_folder)
            def key(name):
                subprocess.run(['xdotool', 'key', name], check=True)
                time.sleep(.2)
            wait(lambda: (drafts / '001.proof').exists(), 'The board search found no route')
            wait(lambda: driver.showing('Winnable'), 'The found route did not show')
            key('Tab')
            key('Down')
            # The continuation from the stray move fails; the board still wins.
            def continued():
                seen = profile / 'continuation-seen'
                return seen.exists() and seen.read_text() == '3'
            wait(continued, 'No continuation search ran from the stray move')
            time.sleep(.6)
            labels = driver.labels()
            assert not any('no continuation' in label.lower() or 'no route' in label.lower() for label in labels), labels
            assert any('winnable' in label.lower() for label in labels), labels
            assert not (drafts / '001.check').exists(), 'A failed continuation was saved as the board verdict'
            key('Tab')
            wait(lambda: driver.showing('Winnable'), 'Edit lost the found route')
            time.sleep(1.0)
            labels = driver.labels()
            assert not any('no route' in label.lower() for label in labels), labels
            assert not (drafts / '001.check').exists(), 'A failed continuation was saved as the board verdict'
        finally:
            for directory in (profile / 'build/editor').glob('check-*'):
                (directory / 'cancel').write_text('1')
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=10)
shutil.rmtree(output)
print('Any route counts: a failed continuation after a stray move keeps the board winnable, in play and in Edit')
