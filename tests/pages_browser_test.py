"""Verify the released LÖVE player and its chunked Pages transport in Chromium."""
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from web_artifacts import checked_web


def main(folder):
    receipt = checked_web(folder)
    if 'data_package' not in receipt:
        raise ValueError('Expected a chunked Pages build')
    environment = dict(os.environ, HARMONY_DESKTOP_RECOVERY='0')
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS',
                'SESSION_MANAGER', 'GDK_DISPLAY', 'SHOVEY_TEST_URL'):
        environment.pop(key, None)
    subprocess.run(['node', ROOT / 'tests/web_release_test.mjs', folder],
                   cwd=ROOT, env=environment, check=True)


if __name__ == '__main__':
    main(Path(sys.argv[1]).resolve())
