"""Run the existing save/proof regressions against the current Lua editor."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BINARY = ROOT / 'build/shovey-editor-save-test'
ENV = {key: value for key, value in os.environ.items()
       if key not in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS')}
ENV['HARMONY_DESKTOP_RECOVERY'] = '0'


def fixture(profile):
    for name in ('levels', 'backup/editor-drafts', 'backup/redesign', 'scripts', 'build'):
        (profile / name).mkdir(parents=True, exist_ok=True)
    board = [12] * 240
    board[13], board[14], board[15] = 10, 7, 0
    def rows(values):
        return [''.join(f'{kind:02x}' for kind in values[at:at + 12]) for at in range(0, 240, 12)]
    levels = dict(edition='classic', width=12, height=20, levels=[
        dict(number=1, cells=rows(board), solution='2'), dict(number=2, cells=rows(board))])
    (profile / 'levels/classic.json').write_text(json.dumps(levels, indent=1) + '\n')
    tiles = [12 if kind == 12 else 77 if kind == 7 else 0 for kind in board]
    (profile / 'levels/approved.json').write_text(json.dumps(dict(levels=[
        dict(number=number, cells=rows(board), tiles=rows(tiles), decorations=rows([0] * 240))
        for number in (21, 22, 23)])))
    (profile / 'backup/redesign/stuck.txt').write_text(''.join(f'classic {n}\n' for n in range(3, 176)))
    shutil.copy2(ROOT / 'build/shovey-solve-classic', profile / 'build/shovey-solve-classic')
    for name in ('editor_store.py', 'editor_actions.py', 'editor_check.py', 'level_rules.py', 'publication_queue.py'):
        shutil.copy2(ROOT / 'scripts' / name, profile / 'scripts' / name)


with tempfile.TemporaryDirectory(prefix='shovey-editor-save-') as temporary:
    work = Path(temporary)
    for target in ('VM', 'native'):
        if target == 'native':
            subprocess.run([str(ROOT / 'scripts/ziran.sh'), 'build', 'tests/developer_editor_save_behavior.lua',
                            '--target', 'native', '-o', str(BINARY)], cwd=ROOT, env=ENV, check=True)
        for mode in ('basic', 'status', 'update'):
            profile = work / f'{target}-{mode}'
            fixture(profile)
            environment = ENV | dict(SHOVEY_EDITOR_TEST_ROOT=str(profile), SHOVEY_EDITOR_TEST_MODE=mode)
            command = ([str(ROOT / 'scripts/ziran.sh'), 'run', 'tests/developer_editor_save_behavior.lua']
                       if target == 'VM' else [str(BINARY)])
            subprocess.run(command, cwd=ROOT, env=environment, check=True, timeout=90)
print('Developer editor save/proof regressions passed in VM and native runtime')
