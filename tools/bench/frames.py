"""Measure the frame pacing of the packaged Linux player on a private display.

Start this inside a display of its own, never the desktop in use. It runs the
player as installed, with a disposable profile and no network, and reports the
renderer, frame intervals, CPU and GPU time for each screen.

    python3 tools/bench/frames.py --player build --output frames.json
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import statistics
import struct
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
HEADER = struct.Struct('<128s4I')
FRAME = struct.Struct('<4Q')
MISSING = 2 ** 64 - 1


def xdo(*arguments):
    return subprocess.check_output(['xdotool', *map(str, arguments)], text=True, stderr=subprocess.DEVNULL).strip()


def read(path):
    data = path.read_bytes()
    name, count, width, height, _ = HEADER.unpack_from(data)
    frames = [FRAME.unpack_from(data, HEADER.size + FRAME.size * i) for i in range(count)]
    return name.split(b'\0')[0].decode(), (width, height), frames


def spread(values):
    ordered = sorted(values)
    return dict(median=round(statistics.median(ordered), 3),
                p95=round(ordered[int(.95 * (len(ordered) - 1))], 3),
                p99=round(ordered[int(.99 * (len(ordered) - 1))], 3),
                max=round(ordered[-1], 3))


def summarize(frames, start, end, refresh):
    """Frames presented between two monotonic times, in milliseconds."""
    chosen = [i for i in range(1, len(frames)) if start <= frames[i][0] < end]
    if len(chosen) < 2:
        raise SystemExit(f'Only {len(chosen)} frames in {(end - start) / 1e9:.1f} s')
    intervals = [(frames[i][1] - frames[i - 1][1]) / 1e6 for i in chosen]
    gpu = [frames[i][3] / 1e6 for i in chosen if frames[i][3] != MISSING]
    period = 1000 / refresh
    return dict(frames=len(chosen), interval_ms=spread(intervals),
                late=sum(value > 1.5 * period for value in intervals),
                cpu_ms=spread(frames[i][2] / 1e6 for i in chosen),
                swap_ms=spread((frames[i][1] - frames[i][0]) / 1e6 for i in chosen),
                gpu_ms=spread(gpu) if gpu else None,
                # Seconds into the screen and CPU ms, to tell a steady cost from a periodic one.
                busiest=[[round((frames[i][0] - start) / 1e9, 2), round(frames[i][2] / 1e6, 2)]
                         for i in sorted(sorted(chosen, key=lambda i: frames[i][2])[-6:])])


def environment(profile, probe, samples):
    env = {key: os.environ[key] for key in ('PATH', 'DISPLAY', 'LD_LIBRARY_PATH', '__EGL_VENDOR_LIBRARY_FILENAMES',
                                            'LIBGL_DRIVERS_PATH', 'GBM_BACKENDS_PATH', 'FONTCONFIG_FILE', 'LP_NUM_THREADS')
           if key in os.environ}
    for key, name in dict(HOME='home', XDG_DATA_HOME='data', XDG_CONFIG_HOME='config',
                          XDG_CACHE_HOME='cache', XDG_RUNTIME_DIR='runtime').items():
        (profile / name).mkdir(mode=0o700)
        env[key] = str(profile / name)
    # A real sound server would play the walk aloud.
    env.update(LANG='en_US.UTF-8', PULSE_SERVER='unix:/nonexistent', LD_PRELOAD=str(probe),
               SHOVEY_FRAMES=str(samples))
    return env


def measure(player, probe, size, seconds, refresh):
    route = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][0]['solution']
    with tempfile.TemporaryDirectory(prefix='shovey-frames-') as scratch:
        scratch = Path(scratch)
        samples = scratch / 'frames'
        env = environment(scratch, probe, samples)
        records = scratch / 'data/love/arcade.shovey'
        records.mkdir(parents=True)
        # Answer the first-run question, which would cover the board.
        (records / 'level-updates').write_text('off')
        command = [str(player / 'shovey')]
        if shutil.which('unshare') and not subprocess.run(['unshare', '-rn', 'true'], stderr=subprocess.DEVNULL).returncode:
            command = ['unshare', '-rn', *command]
        with (scratch / 'log').open('w') as log:
            process = subprocess.Popen(command, env=env, stdout=log, stderr=log)
        try:
            deadline = time.monotonic() + 60
            window = None
            while not window:
                if process.poll() is not None or time.monotonic() > deadline:
                    raise SystemExit((scratch / 'log').read_text() or 'The player opened no window')
                time.sleep(.1)
                try:
                    window = xdo('search', '--onlyvisible', '--name', '^Shovey$').split()[0]
                except (subprocess.CalledProcessError, IndexError):
                    window = None
            xdo('windowmove', window, 0, 0)
            xdo('windowsize', window, *size)
            xdo('windowfocus', window)
            time.sleep(4)
            marks = {}

            def phase(name, action=None):
                start = time.monotonic_ns()
                if action:
                    action()
                time.sleep(max(0, seconds - (time.monotonic_ns() - start) / 1e9))
                marks[name] = start, time.monotonic_ns()

            def picture(name):
                if args.pictures:
                    args.pictures.mkdir(parents=True, exist_ok=True)
                    subprocess.run(['import', '-window', window, args.pictures / f'{size[0]}x{size[1]}-{name}.png'],
                                   check=True)

            def wheel():
                xdo('mousemove', '--window', window, size[0] // 2, size[1] // 2)
                for button in (5, 4) * 6:
                    xdo('click', '--repeat', 5, '--delay', 25, button)

            def walk():
                turned = size[0] > size[1]
                for step in route[:50]:
                    if time.monotonic_ns() - begun > seconds * 1e9:
                        break
                    walked.append(step)
                    xdo('key', ('Left', 'Up', 'Right', 'Down')[(int(step) + (3 if turned else 0)) % 4])
                    time.sleep(.12)

            phase('title')
            picture('title')
            # The Levels button sits left of the start button, by the bottom edge.
            xdo('mousemove', '--window', window, size[0] // 2 - 142, size[1] - (64 if size[0] > size[1] else 100),
                'click', 1)
            time.sleep(1.5)
            phase('levels', wheel)
            picture('levels')
            xdo('key', 'Escape')
            time.sleep(1.5)
            xdo('key', 'Return')
            time.sleep(2)
            # Return closes each guide prompt and does nothing on a bare board.
            for _ in range(6):
                xdo('key', 'Return')
                time.sleep(.2)
            phase('rest')
            picture('rest')
            walked = []
            begun = time.monotonic_ns()
            phase('walk', walk)
            picture('walk')
            save = (records / 'local.campaign').read_text()
            moves = int(save[(1006 if save[:2] in ('C5', 'C6') else 179) + 12:][:8], 16)
            if moves != len(walked):
                raise SystemExit(f'Walked {len(walked)} steps but the save holds {moves}: {save[:6]}')
            renderer, drawn, frames = read(samples)
            if process.poll() is not None:
                raise SystemExit((scratch / 'log').read_text())
            first = frames[0][0]
            return dict(renderer=renderer, size=drawn, frames=len(frames), moves=moves,
                        startup_late=sum((b[1] - a[1]) / 1e6 > 50 for a, b in zip(frames, frames[1:]) if b[0] < first + 4e9),
                        screens={name: summarize(frames, *marks[name], refresh) for name in marks})
        finally:
            process.terminate()
            try:
                process.wait(10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--player', type=Path, default=ROOT / 'build', help='folder holding the shovey launcher')
    parser.add_argument('--probe', type=Path, help='frames.c built as a shared library')
    parser.add_argument('--sizes', nargs='+', default=['480x820', '1152x720'])
    parser.add_argument('--seconds', type=float, default=6)
    parser.add_argument('--refresh', type=float, default=60)
    parser.add_argument('--repeat', type=int, default=1)
    parser.add_argument('--pictures', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    if int(os.environ['DISPLAY'].split(':')[-1].split('.')[0]) == 0:
        raise SystemExit('Use a private display')
    with tempfile.TemporaryDirectory(prefix='shovey-frames-probe-') as scratch:
        probe = args.probe
        if not probe:
            probe = Path(scratch) / 'frames.so'
            subprocess.run(['cc', '-O2', '-Wall', '-Wextra', '-shared', '-fPIC', '-o', probe,
                            ROOT / 'tools/bench/frames.c', '-lEGL', '-lGLESv2', '-ldl'], check=True)
        results = []
        for size in args.sizes:
            for _ in range(args.repeat):
                results.append(measure(args.player.resolve(), Path(probe).resolve(),
                                       tuple(map(int, size.split('x'))), args.seconds, args.refresh))
    with open('/proc/loadavg') as stream:
        report = dict(load=stream.read().split()[:3], refresh=args.refresh, runs=results)
    text = json.dumps(report, indent=1) + '\n'
    if args.output:
        args.output.write_text(text)
    sys.stdout.write(text)
