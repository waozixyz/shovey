#!/usr/bin/env python3
"""Release gates: another commit's build, wrong tags and bad uploads cannot publish."""
import importlib.util
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('release', ROOT / 'scripts/downloads-release.py')
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)
spec = importlib.util.spec_from_file_location('android_release', ROOT / 'scripts/android-release.py')
android = importlib.util.module_from_spec(spec)
spec.loader.exec_module(android)


class ReuseTests(unittest.TestCase):
    def test_only_matching_verified_release_replaces_the_reference(self):
        for failure in (None, 'draft', 'commit', 'digest_missing', 'corrupt', 'signer', 'code', 'tag_changed'):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as scratch:
                root = Path(scratch)
                (root / 'version.json').write_text(json.dumps({'version': '1.2.3', 'version_code': 9}))
                output = root / 'reference.apk'
                output.write_bytes(b'preserved reference')
                payload = b'new release APK'
                revision = '1' * 40
                commits = 0
                def api(path):
                    nonlocal commits
                    if path == 'releases/tags/v1.2.3':
                        return {'draft': failure == 'draft', 'tag_name': 'v1.2.3', 'assets': [{
                            'name': 'shovey-v1.2.3.apk', 'digest': None if failure == 'digest_missing'
                            else 'sha256:' + hashlib.sha256(payload).hexdigest()}]}
                    self.assertEqual(path, 'commits/v1.2.3')
                    commits += 1
                    return {'sha': '2' * 40 if failure == 'commit' or
                            (failure == 'tag_changed' and commits > 1) else revision}
                def download(command, **options):
                    self.assertEqual(command[:4], ['gh', 'release', 'download', 'v1.2.3'])
                    folder = Path(command[command.index('--dir') + 1])
                    (folder / 'shovey-v1.2.3.apk').write_bytes(b'corrupt' if failure == 'corrupt' else payload)
                def verify(*args):
                    self.assertEqual(args[0].read_bytes(), payload)
                    if failure == 'signer':
                        raise AssertionError('Wrong signer')
                    return {'version_code': 10 if failure == 'code' else 9}
                with patch.object(android, 'ROOT', root), patch.object(android, 'github', side_effect=api), \
                        patch.object(android.subprocess, 'run', side_effect=download), \
                        patch.object(android, 'verify', side_effect=verify) as checked:
                    if failure:
                        with self.assertRaises((ValueError, AssertionError)):
                            android.reuse_release(output, '1.2.3', revision, root)
                        self.assertEqual(output.read_bytes(), b'preserved reference')
                    else:
                        android.reuse_release(output, '1.2.3', revision, root)
                        checked.assert_called_once()
                        self.assertEqual(output.read_bytes(), payload)


class ReleaseTests(unittest.TestCase):
    def run_gate(self, other_commit=False, rehearse=False, wrong_tag=False, bad_readback=False):
        with tempfile.TemporaryDirectory() as scratch:
            folder = Path(scratch)
            revision = '1' * 40
            (folder / 'version.json').write_text(json.dumps({'version': '1.2.3', 'version_code': 9}))
            (folder / 'src').mkdir()
            (folder / 'src/CHANGELOG.md').write_text('## [1.2.3] - 2026-11-22\n\n- Release notes.\n')
            downloads = folder / 'native/downloads'
            downloads.mkdir(parents=True)
            for name in release.names('1.2.3'):
                (downloads / name).write_bytes(name.encode())
            (folder / 'native/revision').write_text(('2' * 40 if other_commit else revision) + '\n')
            mutations = []
            def api(base, path, token, method='GET', data=None, missing=False):
                if method != 'GET':
                    mutations.append((base, path, method, data))
                self.assertEqual(base, release.GITHUB)
                if path.startswith('/releases/tags/'):
                    return None
                if path.startswith('/git/ref/tags/'):
                    return {'ref': 'refs/tags/v1.2.3'}
                if path == '/commits/v1.2.3':
                    return {'sha': '2' * 40 if wrong_tag else revision}
                if path == '/releases':
                    self.assertTrue(data['draft'])
                    return dict(data, id=9, assets=[], upload_url='https://uploads.github.com/repos/waozixyz/shovey/releases/9/assets{?name,label}')
                if path == '/releases/9':
                    self.assertEqual(set(uploads), release.names('1.2.3'))
                    assets = [{'name': name, 'digest': 'sha256:' + hashlib.sha256(name.encode()).hexdigest()} for name in uploads]
                    if bad_readback:
                        assets[0]['digest'] = 'corrupt'
                    return dict(tag_name='v1.2.3', target_commitish=revision, assets=assets, draft=method=='GET')
                self.fail('Unexpected API operation: ' + path)
            uploads = []
            def upload_github(upload_url, path, token):
                uploads.append(path.name)
            env = {'GITHUB_ACTIONS': 'true', 'GITHUB_SERVER_URL': 'https://github.com',
                   'GITHUB_REPOSITORY': release.REPO, 'GITHUB_REF': 'refs/heads/master',
                   'RELEASE_REVISION': revision, 'GH_TOKEN': 'test-only',
                   'SHOVEY_BUILD': str(folder / 'native'), 'SHOVEY_REHEARSE': str(rehearse).lower()}
            with patch.object(release, 'ROOT', folder), patch.dict(os.environ, env), \
                    patch.object(release.subprocess, 'check_output', return_value=revision), \
                    patch.object(release, 'request', side_effect=api), \
                    patch.object(release, 'verify') as verification, \
                    patch.object(release, 'upload_github', side_effect=upload_github):
                if other_commit or wrong_tag or bad_readback:
                    with self.assertRaises((SystemExit, ValueError)):
                        release.main()
                    self.assertFalse(any(method == 'PATCH' for _, _, method, _ in mutations))
                    if other_commit:
                        self.assertEqual(mutations, [])
                        verification.assert_not_called()
                elif rehearse:
                    release.main()
                    verification.assert_called_once()
                    self.assertEqual(mutations, [])
                    self.assertEqual(uploads, [])
                else:
                    release.main()
                    verification.assert_called_once()
                    self.assertEqual(mutations[-1][0:3], (release.GITHUB, '/releases/9', 'PATCH'))
                    self.assertFalse(mutations[-1][3]['draft'])

    def test_another_commits_build_never_creates_release(self):
        self.run_gate(other_commit=True)

    def test_rehearsal_verifies_and_publishes_nothing(self):
        self.run_gate(rehearse=True)

    def test_unexpected_download_never_publishes(self):
        with tempfile.TemporaryDirectory() as scratch:
            build = Path(scratch)
            (build / 'downloads').mkdir()
            (build / 'revision').write_text('1' * 40)
            for name in [*release.names('1.2.3'), 'extra.apk']:
                (build / 'downloads' / name).write_bytes(b'apk')
            with self.assertRaises(ValueError):
                release.collect(build, '1' * 40, '1.2.3')
            (build / 'downloads/extra.apk').unlink()
            self.assertEqual(release.collect(build, '1' * 40, '1.2.3'), build / 'downloads')

    def test_wrong_source_tag_never_publishes(self):
        self.run_gate(wrong_tag=True)

    def test_bad_upload_never_publishes(self):
        self.run_gate(bad_readback=True)

    def test_success_requires_five_verified_digests(self):
        self.run_gate()

    def test_session_cannot_publish(self):
        with patch.dict(os.environ, {'GITHUB_ACTIONS': 'false'}), \
                patch.object(release, 'request') as api:
            with self.assertRaises(SystemExit):
                release.main()
            api.assert_not_called()


if __name__ == '__main__':
    unittest.main()
