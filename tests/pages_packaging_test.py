"""Pages output preserves released bytes and rejects oversized deploy files."""
import contextlib
import copy
import io
import os
import subprocess
import textwrap
from unittest import mock
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('prepare_pages', ROOT / 'scripts/prepare-pages.py')
pages = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pages)


class PagesPackaging(unittest.TestCase):
    def fixture(self, folder, size):
        sample = b'Classic level previews\x00'
        data = (sample * (size // len(sample) + 1))[:size]
        (folder / 'index-native-module.data').write_bytes(data)
        (folder / 'index.html').write_text('<!doctype html><script type="module" src="index.js"></script>')
        for name in ('index.js', 'index.wasm', 'index-web.zx', 'index-native-module.mjs'):
            (folder / name).write_bytes(name.encode())
        files = {p.name: pages.file_record(p) for p in folder.iterdir()}
        (folder / 'build.json').write_text(json.dumps(dict(id='arcade.shovey-player', entry='main.lua',
            island_bundled=False, revision='released', source_revision='released', version='0.6.164', files=files)))
        return data

    def test_exact_reassembly_boundaries_and_release_identity(self):
        work = Path(tempfile.gettempdir())
        for size in (1, pages.CHUNK_SIZE, pages.CHUNK_SIZE + 1, 37323153):
            with self.subTest(size=size), tempfile.TemporaryDirectory(dir=work) as temporary:
                folder = Path(temporary)
                original = self.fixture(folder, size)
                original_identity = json.loads((folder / 'build.json').read_text())['files']
                manifest = pages.prepare_pages(folder, 'packaging')
                chunks = [(folder / chunk['name']).read_bytes() for chunk in manifest['chunks']]
                self.assertEqual(b''.join(chunks), original)
                self.assertEqual(manifest['sha256'], hashlib.sha256(original).hexdigest())
                for chunk, content in zip(manifest['chunks'], chunks):
                    self.assertEqual(chunk['size'], len(content))
                    self.assertEqual(chunk['sha256'], hashlib.sha256(content).hexdigest())
                    self.assertLessEqual(len(content), pages.CHUNK_SIZE)
                    self.assertEqual(Path(chunk['name']).name, chunk['name'])
                self.assertFalse((folder / 'index-native-module.data').exists())
                receipt = json.loads((folder / 'build.json').read_text())
                self.assertEqual(receipt['source_revision'], 'released')
                self.assertEqual(receipt['version'], '0.6.164')
                self.assertEqual(receipt['files'], original_identity)
                self.assertEqual(receipt['packaging_revision'], 'packaging')
                self.assertTrue(all(p.stat().st_size <= pages.LIMIT for p in folder.rglob('*') if p.is_file()))

    def test_repackaging_binds_deployed_bytes_to_original_release(self):
        for name in ('index-web.zx', 'index-native-module-core.mjs', 'index-native-module.data.part-0000'):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as temporary:
                folder = Path(temporary)
                self.fixture(folder, 10)
                manifest = pages.prepare_pages(folder, 'packaging')
                self.assertEqual(pages.prepare_pages(folder), manifest)
                receipt = json.loads((folder / 'build.json').read_text())
                (folder / name).write_bytes(b'other game')
                record = pages.file_record(folder / name)
                receipt['deployment_files'][name] = record
                if name.endswith('0000'):
                    manifest['chunks'][0]['sha256'] = manifest['sha256'] = record['sha256']
                    path = folder / receipt['data_package']
                    path.write_text(json.dumps(manifest))
                    receipt['deployment_files'][path.name] = pages.file_record(path)
                (folder / 'build.json').write_text(json.dumps(receipt))
                with self.assertRaisesRegex(ValueError, 'original release'):
                    pages.prepare_pages(folder)

    def test_whole_output_limit_including_unrelated_file(self):
        work = Path(tempfile.gettempdir())
        with tempfile.TemporaryDirectory(dir=work) as temporary:
            folder = Path(temporary); self.fixture(folder, 10)
            with (folder / 'another.bin').open('wb') as stream: stream.truncate(pages.LIMIT + 1)
            with self.assertRaisesRegex(ValueError, 'another.bin'):
                pages.prepare_pages(folder, 'packaging')

    def test_preflight_symlinks_and_source_identity_before_mutation(self):
        work = Path(tempfile.gettempdir())
        for name in ('index-native-module.data.part-0000', 'index-native-module.data.json', 'index-native-module.data', 'nested'):
            with self.subTest(name=name), tempfile.TemporaryDirectory(dir=work) as temporary:
                folder = Path(temporary); self.fixture(folder, 10)
                sentinel = folder / 'sentinel'; sentinel.write_bytes(b'owner data')
                path = folder / name; path.unlink(missing_ok=True); path.symlink_to(sentinel)
                with self.assertRaisesRegex(ValueError, 'Symlink'):
                    pages.prepare_pages(folder, 'packaging')
                self.assertEqual(sentinel.read_bytes(), b'owner data')
                self.assertFalse((folder / 'index-native-module.data.json').is_file() and name != 'index-native-module.data.json')
        with tempfile.TemporaryDirectory(dir=work) as temporary:
            folder = Path(temporary); self.fixture(folder, 10)
            (folder/'index.wasm').write_bytes(b'wrong release')
            with self.assertRaisesRegex(ValueError, 'do not match'):
                pages.prepare_pages(folder, 'packaging')
            self.assertFalse((folder/'index-native-module.data.json').exists())

    def workflow_python(self, marker):
        source = (ROOT/'.github/workflows/web.yml').read_text()
        source = source[source.index(marker):]
        begin = source.index("          python3 - <<'PYCODE'")
        source = source[source.index('\n', begin)+1:]
        return textwrap.dedent(source[:source.index('          PYCODE')])

    def test_actual_workflow_artifact_binding(self):
        code = self.workflow_python('- name: Repackage the released site for Pages')
        good = [dict(sha='released'), dict(repository=dict(full_name='waozixyz/shovey'),
                    head_sha='released', path='.github/workflows/web.yml'),
                dict(jobs=[dict(name='Build the site from the newest release', conclusion='success')])]
        receipt = dict(version='0.6.164', source_revision='released')
        cases = [(good, receipt, True)]
        for at, key, value in ((1,'head_sha','wrong'), (1,'path','other.yml'),
                               (1,'repository',dict(full_name='other/repo')), (2,'jobs',[])):
            changed = copy.deepcopy(good); changed[at][key]=value
            cases.append((changed, receipt, False))
        cases.append((good, dict(version='0.6.163', source_revision='released'), False))
        cases.append((good, dict(version='0.6.164', source_revision='wrong'), False))
        for responses, build, accepted in cases:
            with mock.patch.dict(os.environ, SITE_RUN='41439077406', VERSION='0.6.164'), \
                 mock.patch('subprocess.check_output', side_effect=[json.dumps(v).encode() for v in responses]), \
                 mock.patch('builtins.open', return_value=io.StringIO(json.dumps(build))):
                if accepted: exec(code, {})
                else:
                    with self.assertRaises(AssertionError): exec(code, {})

    def test_actual_workflow_changed_path_gate(self):
        code = self.workflow_python('- id: scope')
        for paths, expected in (('scripts/prepare-pages.py\nsite/index.html', 'game=false'),
                                ('game/player.lua', 'game=true'), ('', 'game=true'),
                                ('packaging/fdroid/metadata/xyz.waozi.shovey.yml\nart/modern/preview.png', 'game=false'),
                                ('tools/art/master.png\ngame/player.lua', 'game=true')):
            output = io.StringIO()
            with mock.patch.dict(os.environ, BEFORE='before'), \
                 mock.patch('subprocess.check_output', side_effect=[paths, 'Shovey-Site-Only: true']), contextlib.redirect_stdout(output):
                exec(code, {})
            self.assertEqual(output.getvalue().strip(), expected)

    def test_actual_scope_shell_without_ripgrep(self):
        source = (ROOT/'.github/workflows/web.yml').read_text().split('      - id: scope', 1)[1]
        script = textwrap.dedent(source.split('        run: |\n', 1)[1].split('  build:', 1)[0])
        work = Path(tempfile.gettempdir())
        with tempfile.TemporaryDirectory(dir=work) as temporary:
            folder = Path(temporary)
            git = folder/'git'
            git.write_text("#!/usr/bin/python3\nimport os,sys\nif sys.argv[1]=='log': print(os.environ['TEST_MESSAGE'])\nelif sys.argv[1]=='diff': print(os.environ['TEST_CHANGED'])\nelif sys.argv[1]!='cat-file': sys.exit(2)\n")
            git.chmod(0o700)
            cases = [('push','false','Shovey-Site-Only: true','scripts/prepare-pages.py','game=false'),
                     ('push','false','Ordinary game change','scripts/prepare-pages.py','game=true'),
                     ('push','false','Shovey-Site-Only: true','game/player.lua','game=true'),
                     ('workflow_dispatch','true','Ordinary game change','game/player.lua','game=false'),
                     ('push','false','Update F-Droid','packaging/fdroid/metadata/xyz.waozi.shovey.yml','game=false'),
                     ('push','false','Preview only','art/modern/preview.png','game=false'),
                     ('push','false','Preview and game','art/modern/preview.png\ngame/player.lua','game=true')]
            for event, site_only, message, changed, expected in cases:
                result = folder/'output'; result.write_text('')
                env = dict(os.environ, PATH=str(folder)+os.pathsep+os.defpath,
                           GITHUB_EVENT_NAME=event, SITE_ONLY=site_only, BEFORE='before',
                           TEST_MESSAGE=message, TEST_CHANGED=changed, GITHUB_OUTPUT=str(result))
                # Reproduce the bare runner where ripgrep was unavailable.
                subprocess.run(['bash','--noprofile','--norc','-eo','pipefail','-c',
                                'rg() { return 127; };\n'+script], env=env, check=True)
                self.assertEqual(result.read_text().strip(), expected)

    def test_downloads_event_requires_actual_released_source(self):
        workflow = (ROOT/'.github/workflows/web.yml').read_text()
        section = workflow.split('      - name: Check for a release the site does not have yet',1)[1]
        script = textwrap.dedent(section.split('        run: |\n',1)[1].split('\n      - name:',1)[0])
        with tempfile.TemporaryDirectory(prefix='shovey-pages-downloads-') as temporary:
            folder = Path(temporary)
            gh = folder/'gh'
            gh.write_text("""#!/usr/bin/python3
import json,os,sys
if sys.argv[1:3]==['release','list']: print('v0.6.164')
elif '/jobs?' in sys.argv[2]: print(json.dumps(dict(jobs=[dict(name='Attach the F-Droid and Google Play editions',status='completed',conclusion=os.environ['TEST_RELEASE_JOB'])])))
elif '/commits/' in sys.argv[2]: print(json.dumps(dict(sha='released-source')))
else: print(json.dumps(dict(repository=dict(full_name='waozixyz/shovey'),path='.github/workflows/downloads.yml',status='completed',conclusion=os.environ['TEST_RUN_CONCLUSION'],head_sha=os.environ['RELEASE_SOURCE'],display_title=os.environ['TEST_TITLE'])))
""")
            curl = folder/'curl'
            curl.write_text('#!/usr/bin/python3\nprint(\'{"version":"0.6.163"}\')\n')
            for path in (gh,curl): path.chmod(0o700)
            for source, title, release_job, conclusion, expected in (
                    ('packaging-source','packaging-source','success','success','false'),
                    ('packaging-source','released-source (rehearsal)','success','success','false'),
                    ('packaging-source','released-source','success','failure','false'),
                    ('packaging-source','released-source','success','success','true'),
                    ('released-source','released-source','skipped','success','false'),
                    ('released-source','released-source','success','failure','false'),
                    ('released-source','released-source','success','success','true')):
                result = folder/'output'; result.write_text('')
                env = dict(os.environ, PATH=str(folder)+os.pathsep+os.defpath,
                           GITHUB_EVENT_NAME='workflow_run', RELEASE_SOURCE=source, RELEASE_RUN='123', TEST_TITLE='Shovey build '+title, TEST_RELEASE_JOB=release_job, TEST_RUN_CONCLUSION=conclusion, GITHUB_OUTPUT=str(result))
                subprocess.run(['bash','--noprofile','--norc','-eo','pipefail','-c',script],env=env,check=True,stdout=subprocess.DEVNULL)
                self.assertEqual(result.read_text().splitlines(),['version=0.6.164','publish='+expected])
            for event in ('push', 'pull_request', 'workflow_dispatch'):
                result.write_text('')
                env = dict(os.environ, PATH=str(folder)+os.pathsep+os.defpath,
                           GITHUB_EVENT_NAME=event, REUSE_RELEASE='', GITHUB_OUTPUT=str(result))
                subprocess.run(['bash','--noprofile','--norc','-eo','pipefail','-c',script],
                               cwd=ROOT, env=env, check=True, stdout=subprocess.DEVNULL)
                version = json.loads((ROOT/'version.json').read_text())['version']
                self.assertEqual(result.read_text().splitlines(),
                                 ['version='+version, 'current=true', 'publish=true'])


if __name__ == '__main__': unittest.main()
