"""Exercise the editor's real JSON reader and byte-preserving writer."""
import json, os, shutil, subprocess, sys, tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
temporary = tempfile.TemporaryDirectory(prefix='shovey-editor-parser-')
work = Path(temporary.name)
sys.path.insert(0, str(root / 'scripts'))
import editor_store as store
for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS'):
    os.environ.pop(key, None)
os.environ['HARMONY_DESKTOP_RECOVERY'] = '0'
profile = work / 'profile'
(profile / 'levels').mkdir(parents=True, exist_ok=True)
(profile / 'assets/shovey/sprites').mkdir(parents=True, exist_ok=True)
(profile / 'backup/editor-drafts').mkdir(parents=True, exist_ok=True)
shutil.copyfile(root / 'assets/shovey/sprites/atlas.frames', profile / 'assets/shovey/sprites/atlas.frames')
(profile / 'scripts').mkdir()
shutil.copyfile(root / 'scripts/editor_store.py', profile / 'scripts/editor_store.py')
(profile / 'levels/approved.json').write_text('{"levels":[]}')
os.environ['SHOVEY_EDITOR_ROOT'] = str(profile)
data = json.loads((root / 'levels/approved.json').read_text())
data['unknown_metadata'] = {'nested': ['keep', {'cells': ['not a board']}]}
fixture = work / 'fixture.json'
fixture.write_text(json.dumps(data, indent=1) + '\n')
raw = fixture.read_bytes()
assert len(data['levels']) == 175
assert all('engine_variant' in data['levels'][n-1] for n in (93, 125))
(profile / 'levels/classic.json').write_bytes(raw)
binary = root / 'build/shovey-level-editor'
subprocess.run([binary, '--check-file', fixture], check=True)
subprocess.run([binary, '--export-boards', work / 'boards.json'], cwd=profile, check=True)
boards = json.loads((work / 'boards.json').read_text())['boards']
for n in (93, 94, 97, 98, 99, 125):
    level = data['levels'][n-1]
    effective = dict(level, **level.get('engine_variant', {}))
    assert boards[n-1]['number'] == n and boards[n-1]['in_game']
    cells = ''.join(effective['cells'])
    if n == 99:
        # ReadBoard moves legacy terrain from the cell layer to tiles.
        for offset, kind in ((78, '04'), (88, '06')):
            assert cells[offset:offset+2] == kind and boards[n-1]['hex'][480+offset:482+offset] == kind
            cells = cells[:offset] + '00' + cells[offset+2:]
    assert boards[n-1]['hex'][:480] == cells
assert sum(bool(x['in_game']) for x in boards) == 175
# Invoke the byte-preserving writer used by the current Lua editor's save path.
def patch(source, destination, index, insert=False):
    text = source.read_text()
    records = json.loads(text)['levels']
    board = store.board_of(records[min(index, len(records) - 1)])
    board = ('1' if board[0] == '0' else '0') + board[1:]
    destination.write_text(store.replace_record(text, 'levels', index, board, '2', insert))

output=work/'edited.json'
patch(fixture, output, 92)
edited=json.loads(output.read_bytes())
expected=json.loads(raw)
old=expected['levels'][92]['engine_variant']['cells'][0]
expected['levels'][92]['engine_variant']['cells'][0]=('1' if old[0]=='0' else '0')+old[1:]
expected['levels'][92]['engine_variant']['solution']='2'
# Writer materializes inherited fields in the variant when edited.
for field in ('tiles','decorations','solution'):
    if field not in expected['levels'][92]['engine_variant']:
        expected['levels'][92]['engine_variant'][field]=expected['levels'][92][field]
assert edited == expected
subprocess.run([binary,'--check-file',output],check=True)
# Insert at the beginning, middle, and end, retaining every prior record.
for idx in (0, 87, 175):
    result = work / f'insert-{idx}.json'
    patch(fixture, result, idx, True)
    actual = json.loads(result.read_text())
    records = actual['levels']
    assert len(records) == 176 and [x['number'] for x in records] == list(range(1,177))
    for old_idx, old in enumerate(data['levels']):
        restored = dict(records[old_idx + (old_idx >= idx)])
        restored['number'] = old['number']
        assert restored == old
    assert {k:v for k,v in actual.items() if k != 'levels'} == {k:v for k,v in data.items() if k != 'levels'}
    subprocess.run([binary,'--check-file',result],check=True)
# A later save reads the bytes written by the first, then edits a second variant.
second = work/'second.json'
patch(output, second, 124)
second_data = json.loads(second.read_text())
assert second_data['levels'][92] == edited['levels'][92]
assert second_data['levels'][124]['engine_variant']['solution'] == '2'
# An empty variant inherits the base; a missing solution must remain safe.
empty = json.loads(raw)
empty['levels'][92]['engine_variant'] = {}
empty['levels'][92].pop('solution', None)
empty_file = work/'empty.json'
empty_file.write_text(json.dumps(empty, indent=1)+'\n')
empty_out = work/'empty-edited.json'
patch(empty_file, empty_out, 92)
empty_result = json.loads(empty_out.read_text())
assert empty_result['levels'][92]['engine_variant']['solution'] == '2'
assert 'solution' not in empty_result['levels'][92]
assert empty_result['levels'][:92] == empty['levels'][:92]
assert empty_result['levels'][93:] == empty['levels'][93:]
# The historical original is an additional local repro when available.
historical = root/'work/level-redesign-97-99/editor-before-normalization-classic.json'
if historical.exists(): subprocess.run([binary,'--check-file',historical],check=True)
print('175 records, variants, metadata, insertions and repeated saves verified')
