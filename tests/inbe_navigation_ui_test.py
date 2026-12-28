"""Exercise the current portable Classic/editor adapter in a real Love host.

Replaces the obsolete Inbe database/legacy-driver fixture. The native run gets
only its executable and the two production guest images, in an empty directory.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

from PIL import Image, ImageChops, ImageDraw
from private_ui import private_environment

ROOT = Path(__file__).resolve().parents[1]
SCENES = ('host-before', 'classic-title', 'classic-profile', 'classic-question',
          'classic-won', 'classic-next', 'editor-home', 'editor-board', 'host-after')
AREA = (96, 88, 576, 908)


def exercise(args):
    with tempfile.TemporaryDirectory(prefix='shovey-hosted-') as temporary:
        work = Path(temporary)
        runtime = work / 'runtime'
        runtime.mkdir()
        for name in ('shovey.zx', 'shovey-editor.zx'):
            shutil.copy2(args.images / name, runtime / name)
        environment = private_environment(work / 'profile', {
            'SHOVEY_GUEST_IMAGES': str(runtime), 'SHOVEY_HOSTED_CONTROL': str(work),
            'SHOVEY_HOSTED_ROUTE': json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution'],
            'SDL_AUDIODRIVER': 'dummy'})
        if getattr(args, 'signed_in', False):
            generated = subprocess.run([str(ROOT / 'scripts/ziran.sh'), 'run',
                str(ROOT / 'tests/editor_access_account.ts')], cwd=ROOT,
                capture_output=True, text=True, check=True)
            account = json.loads(generated.stdout.strip().splitlines()[-1])
            assert len(account['owner']) == 64
            assert json.loads(account['profile'])['nodes'] == ['https://127.0.0.1:1']
            folder = Path(environment['XDG_DATA_HOME']) / 'ziran/entity'
            folder.mkdir(parents=True, exist_ok=True)
            key = folder / 'account.key'
            key.write_text(account['key']); key.chmod(0o600)
            (folder / f'entity.{account["owner"]}.json').write_text(account['profile'])
            environment['SHOVEY_HOSTED_OWNER'] = account['owner']
        if args.vm:
            environment['XDG_CACHE_HOME'] = os.environ.get('XDG_CACHE_HOME', str(Path.home() / '.cache'))
            command = [str(ROOT / 'scripts/ziran.sh'), 'run', str(ROOT / 'tests/hosted_player_check.lua')]
        else:
            executable = runtime / 'host'
            shutil.copy2(args.binary, executable)
            command = [str(executable)]
            assert {item.name for item in runtime.iterdir()} == {'host', 'shovey.zx', 'shovey-editor.zx'}
        log = work / 'app.out'
        with log.open('w') as output:
            child = subprocess.Popen(command, cwd=runtime, env=environment, stdout=output, stderr=subprocess.STDOUT)
            def diagnostics():
                with log.open('rb') as stream:
                    stream.seek(max(0, log.stat().st_size - 5000))
                    return stream.read().decode(errors='replace')
            def wait(predicate, description, timeout=90):
                deadline = time.monotonic() + timeout
                while time.monotonic() < deadline:
                    output = diagnostics()
                    if any(line.startswith('Error: ') for line in output.splitlines()):
                        raise AssertionError(description + '\n' + output)
                    assert child.poll() is None, f'Hosted process exited {child.returncode}; scene={status()!r}; progress={progress()!r}\n' + diagnostics()
                    if value := predicate():
                        return value
                    time.sleep(.04)
                raise AssertionError(description + '\n' + diagnostics())
            def window():
                result = subprocess.run(['xdotool', 'search', '--onlyvisible', '--pid', str(child.pid)],
                                        capture_output=True, text=True)
                return result.stdout.split() if result.returncode == 0 else None
            def status():
                marker = work / 'status'
                return marker.read_text() if marker.exists() else ''
            def progress():
                marker = work / 'progress'
                return marker.read_text() if marker.exists() else ''
            try:
                target = wait(window, 'No hosted test window', timeout=300)[0]
                baseline = None
                for name in SCENES:
                    wait(lambda: status() == name, f'Missing hosted scene {name}', timeout=150)
                    time.sleep(.10)
                    assert child.poll() is None, diagnostics()
                    picture = work / 'scene.png'
                    subprocess.run(['import', '-window', target, str(picture)], check=True, timeout=10)
                    with Image.open(picture) as source:
                        image = source.convert('RGB')
                    assert image.size == (800, 1000), image.size
                    if baseline is None:
                        baseline = image.copy()
                    else:
                        difference = ImageChops.difference(baseline, image)
                        if name != 'host-after':
                            assert len(image.crop(AREA).getcolors(1000000)) > 50, f'{name}: guest content is blank'
                            ImageDraw.Draw(difference).rectangle((AREA[0], AREA[1], AREA[2] - 1, AREA[3] - 1), fill=0)
                        assert difference.getbbox() is None, f'{name}: guest painted outside its content rectangle'
                    (work / 'continue').write_text(name)
                # The host's real control remains usable after the guest leaves.
                subprocess.run(['xdotool', 'mousemove', '--window', target, '684', '958', 'click', '1'], check=True)
                child.wait(timeout=30)
                assert child.returncode == 0 and status() == 'done', diagnostics()
                print(diagnostics().strip().splitlines()[-1])
            finally:
                if child.poll() is None:
                    child.terminate()
                    try:
                        child.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        child.kill(); child.wait(timeout=10)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binary', type=Path, default=ROOT / 'build/shovey-hosted-check')
    parser.add_argument('--images', type=Path, default=ROOT / 'build/games')
    parser.add_argument('--vm', action='store_true')
    args = parser.parse_args()
    for signed_in in (False, True):
        args.signed_in = signed_in
        exercise(args)


if __name__ == '__main__':
    main()
