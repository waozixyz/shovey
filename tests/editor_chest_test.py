"""Hidden-room saves preserve the campaign."""
import importlib.util
import json
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def module(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / 'scripts' / f'{name}.py')
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


saver = module('editor_chest')
source = json.loads((ROOT / 'levels/approved.json').read_text())
hidden = next(level for level in source['hidden_levels'] if level['name'] == '29a')
raw = ''.join(hidden['cells'] + hidden['tiles'] + hidden['decorations'])
fixture_root = ROOT / 'build/editor-chest-unit'
fixture_root.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=fixture_root) as temporary:
    root = Path(temporary)
    (root / 'levels').mkdir()
    drafts = root / 'backup/editor-drafts'
    drafts.mkdir(parents=True)
    path = root / 'levels/approved.json'
    path.write_text(json.dumps(source))
    edited = raw[:960] + '39' + raw[962:]
    (drafts / '178.chest-request').write_text(raw + '\n' + edited + '\n' + hidden['solution'] + '\n')
    saver.save(root)
    after = json.loads(path.read_text())
    assert after['levels'] == source['levels']
    assert {key: value for key, value in after.items() if key != 'hidden_levels'} == \
        {key: value for key, value in source.items() if key != 'hidden_levels'}
    assert ''.join(after['hidden_levels'][0]['decorations']).startswith('39')
    assert not list(drafts.glob('*.publication')) and not list(drafts.glob('*.approved'))
    before = path.read_bytes()
    try:
        saver.save(root)
        raise AssertionError('A stale loaded board overwrote a newer saved board')
    except ValueError:
        pass
    assert path.read_bytes() == before
    (drafts / '178.chest-request').write_text('incomplete\n')
    try:
        saver.save(root)
        raise AssertionError('Incomplete board replaced approved data')
    except ValueError:
        pass
    assert path.read_bytes() == before
print('Hidden-room saves preserve all ordinary levels and metadata')
