#!/usr/bin/env python3
"""Verify all five downloads and publish one GitHub release from the tested revision."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
REPO = 'waozixyz/shovey'
GITHUB = 'https://api.github.com/repos/waozixyz/shovey'
SIGNER = '3f687dd9aa7edd8c81b9d3ade255f0b620be7b9fd62783e5f8d7e7f7df658820'


def request(base, path, token, method='GET', data=None, missing=False):
    headers = {'Authorization': 'Bearer ' + token, 'User-Agent': 'Shovey-Downloads/1.0'}
    body = None
    if data is not None:
        body = json.dumps(data).encode()
        headers['Content-Type'] = 'application/json'
    try:
        with urllib.request.urlopen(urllib.request.Request(base + path, body, headers, method=method), timeout=60) as response:
            payload = response.read(4 * 1024 * 1024)
            return json.loads(payload) if payload else None
    except urllib.error.HTTPError as error:
        if missing and error.code == 404:
            return None
        raise RuntimeError(f'{method} {base}{path}: HTTP {error.code}; mutations are never retried automatically') from None


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def names(version):
    return {f'shovey-v{version}.apk',
            f'shovey-v{version}-linux-x86_64.tar.gz',
            f'shovey-v{version}-windows-x86_64.zip',
            f'shovey-{version}-fdroid.apk', f'shovey-v{version}-gplay.apk'}


def collect(build, revision, version):
    """The downloads this run's GitHub jobs built and signed from one commit."""
    if (build / 'revision').read_text().strip() != revision:
        raise ValueError('Build belongs to another source commit')
    downloads = build / 'downloads'
    found = {p.name for p in downloads.iterdir()}
    if found != names(version) or any(p.is_symlink() or not p.is_file() for p in downloads.iterdir()):
        raise ValueError('Release must contain exactly the five expected downloads')
    return downloads


def verify(downloads, output, version, code):
    apk = downloads / f'shovey-v{version}.apk'
    signer = subprocess.check_output(['apksigner', 'verify', '--print-certs', str(apk)], text=True)
    if SIGNER not in signer:
        raise ValueError('Wrong signing key: direct')
    badging = subprocess.check_output(['aapt', 'dump', 'badging', str(apk)], text=True)
    if not re.search(r"^package: name='xyz\.waozi\.shovey' versionCode='" + str(code) + r"' versionName='" + re.escape(version) + "'", badging):
        raise ValueError('Wrong APK version: direct')


def upload_github(upload_url, path, token):
    base = upload_url.split('{', 1)[0]
    parsed = urllib.parse.urlsplit(base)
    if parsed.scheme != 'https' or parsed.netloc != 'uploads.github.com' or not re.fullmatch(
            r'/repos/waozixyz/shovey/releases/\d+/assets', parsed.path):
        raise ValueError('Unexpected GitHub asset endpoint')
    connection = http.client.HTTPSConnection(parsed.netloc, timeout=300)
    try:
        query = urllib.parse.urlencode({'name': path.name})
        connection.putrequest('POST', f'{parsed.path}?{query}')
        connection.putheader('Authorization', 'Bearer ' + token)
        connection.putheader('User-Agent', 'Shovey-Downloads/1.0')
        connection.putheader('Content-Type', 'application/octet-stream')
        connection.putheader('Content-Length', str(path.stat().st_size))
        connection.endheaders()
        with path.open('rb') as stream:
            while block := stream.read(1024 * 1024):
                connection.send(block)
        response = connection.getresponse()
        if response.status != 201:
            raise RuntimeError(f'GitHub asset upload HTTP {response.status}; read release state before retrying')
        return json.loads(response.read(1024 * 1024))
    finally:
        connection.close()


def main():
    if (os.getenv('GITHUB_ACTIONS'), os.getenv('GITHUB_SERVER_URL'), os.getenv('GITHUB_REPOSITORY'),
            os.getenv('GITHUB_REF')) != ('true', 'https://github.com', REPO, 'refs/heads/master'):
        raise SystemExit('Publication runs only in the canonical GitHub Downloads workflow')
    revision = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    if revision != os.environ['RELEASE_REVISION'] or not re.fullmatch('[0-9a-f]{40}', revision):
        raise SystemExit('Checkout does not match the requested source commit')
    version_data = json.loads((ROOT / 'version.json').read_text())
    version, code = version_data['version'], version_data['version_code']
    notes = re.search(r'^## \[' + re.escape(version) + r'\] - [^\n]+\n(.*?)(?=^## |\Z)',
                      (ROOT / 'src/CHANGELOG.md').read_text(), re.M | re.S)[1].strip()
    build = Path(os.environ['SHOVEY_BUILD']).resolve(strict=True)
    downloads = collect(build, revision, version)
    verify(downloads, build, version, code)
    if os.environ.get('SHOVEY_REHEARSE') == 'true':
        print(f'Shovey {version} downloads verified; a rehearsal publishes nothing', flush=True)
        return
    token = os.environ['GH_TOKEN']
    tag = 'v' + version
    if request(GITHUB, '/releases/tags/' + tag, token, missing=True):
        raise SystemExit('Release already exists. Leave its assets unchanged.')
    if request(GITHUB, '/git/ref/tags/' + tag, token, missing=True):
        if request(GITHUB, '/commits/' + tag, token)['sha'] != revision:
            raise SystemExit('Release tag points to another source commit')
    release = request(GITHUB, '/releases', token, 'POST', {
        'tag_name': tag, 'target_commitish': revision, 'name': 'Shovey ' + version,
        'body': notes, 'draft': True,
    })
    if not release['draft'] or release['target_commitish'] != revision or release['assets']:
        raise SystemExit('Unexpected release draft')
    endpoint = '/releases/' + str(release['id'])
    for path in sorted(downloads.iterdir()):
        upload_github(release['upload_url'], path, token)
    draft = request(GITHUB, endpoint, token)
    expected = {path.name: 'sha256:' + digest(path) for path in downloads.iterdir()}
    if (not draft['draft'] or draft['target_commitish'] != revision or draft['tag_name'] != tag
            or {asset['name']: asset.get('digest') for asset in draft['assets']} != expected):
        raise SystemExit('Uploaded downloads differ. Leave the draft for review.')
    if request(GITHUB, '/git/ref/tags/' + tag, token, missing=True):
        if request(GITHUB, '/commits/' + tag, token)['sha'] != revision:
            raise SystemExit('Tag changed during upload')
    published = request(GITHUB, endpoint, token, 'PATCH', {'draft': False, 'make_latest': 'true'})
    if published['draft'] or request(GITHUB, '/commits/' + tag, token)['sha'] != revision:
        raise SystemExit('Published tag verification failed')
    print(f'Published https://github.com/{REPO}/releases/tag/{tag}', flush=True)


if __name__ == '__main__':
    main()
