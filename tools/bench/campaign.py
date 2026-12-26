"""Compare native builds of campaign.lua from the Shovey root."""
import argparse
import hashlib
from pathlib import Path
import resource
from statistics import median
import subprocess


REFERENCE = '9bb4ad0d3fcc6946ea507fd7c52633dd22dff07d0ce05b20754e97364f3ea7de'


def child_cpu():
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return usage.ru_utime + usage.ru_stime


def measure(binary):
    start = child_cpu()
    output = subprocess.check_output([binary.resolve()]).splitlines()
    rows, timing = output[:-1], output[-1]
    if len(rows) != 176 or hashlib.sha256(b'\n'.join(rows)).hexdigest() != REFERENCE:
        raise ValueError(f'{binary} failed the campaign reference')
    label, value = timing.split()
    elapsed = float(value)
    if label != b'actions_ms' or not 0 < elapsed < float('inf'):
        raise ValueError(f'Invalid measurement from {binary}')
    return elapsed, round((child_cpu() - start) * 1000, 3)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    args = parser.parse_args()
    builds = [args.before, args.after]
    samples = [[], []]
    for pair in range(7):
        for index in ((0, 1) if pair % 2 == 0 else (1, 0)):
            samples[index].append(measure(builds[index]))
    print('CPU time in ms for 25,792 actions on 176 boards')
    for column, label in enumerate(('Actions', 'Whole replay process')):
        print(label)
        times = [[pair[column] for pair in series] for series in samples]
        for build, values in zip(builds, times):
            print(build.name, values)
        before, after = map(median, times)
        print(f'Medians {before:.3f} -> {after:.3f} ms, {before / after:.3f}x')


if __name__ == '__main__':
    main()
