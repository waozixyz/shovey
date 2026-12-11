"""Build and exercise the current public editor on a private display, offline."""
import os
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BINARY = ROOT / 'build/public-editor-ui-test'

if __name__ == '__main__':
    if '--ui' in sys.argv:
        from public_editor_ui_test import run
        run()
    else:
        shared = json.loads((ROOT / 'src/editor/shared_assets.json').read_text())
        assert not shared.get('release_copies'), 'Public editor includes campaign previews'
        assert all('/levels' not in copy['from'] for copy in shared['copies'])
        with tempfile.TemporaryDirectory(prefix='shovey-editor-assets-') as work:
            assets = Path(work) / 'assets'
            subprocess.run([sys.executable, str(ROOT / 'scripts/prepare_editor_assets.py'),
                            str(assets), str(Path(work) / 'generated')], cwd=ROOT, check=True)
            assert not list(assets.rglob('*.png')), 'Public editor preparation generated campaign previews'
        entry = 'tests/public_editor_ui_host.lua'
        image = BINARY.with_suffix('.zx')
        subprocess.run([str(ROOT / 'scripts/ziran.sh'), 'build', entry, '-o', str(image)], cwd=ROOT, check=True)
        subprocess.run([str(ROOT / 'scripts/ziran.sh'), 'build', str(image), '--sdk-from', entry,
                        '--target', 'native', '-o', str(BINARY)], cwd=ROOT, check=True)
        environment = {k: v for k, v in os.environ.items() if k not in
                       ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS', 'SESSION_MANAGER', 'GDK_DISPLAY')}
        environment |= {'HARMONY_DESKTOP_RECOVERY': '0', 'SDL_AUDIODRIVER': 'dummy'}
        with tempfile.TemporaryDirectory(prefix='shovey-public-editor-') as work:
            environment['SHOVEY_PUBLIC_EDITOR_TEST_ROOT'] = work
            subprocess.run(['xvfb-run', '-a', '-n', '480', '-s', '-screen 0 1600x1200x24',
                            sys.executable, __file__, '--ui'], cwd=ROOT, env=environment, check=True)
        for script in ('editor_field_test.sh', 'editor_sharing_test.sh'):
            subprocess.run(['sh', str(ROOT / 'tests' / script)], cwd=ROOT, env=environment, check=True)
