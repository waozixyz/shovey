"""The current browser payload's immutable release and file contract."""
import hashlib
import json
from pathlib import Path, PurePosixPath


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def file_record(path):
    return dict(bytes=path.stat().st_size, sha256=digest(path))


def file_name(name):
    if not isinstance(name, str) or not name or '\\' in name:
        raise ValueError('Invalid browser artifact name')
    path = PurePosixPath(name)
    if path.is_absolute() or path.as_posix() != name or any(part in ('..', '.') for part in path.parts):
        raise ValueError('Invalid browser artifact name')
    return name


def checked_web(folder, *, version=None, revision=None):
    folder = Path(folder)
    if folder.is_symlink() or not folder.is_dir():
        raise ValueError('Browser output must be a real directory')
    for path in folder.rglob('*'):
        if path.is_symlink():
            raise ValueError(f'Symlink in browser output: {path}')
    receipt = json.loads((folder / 'build.json').read_text())
    if receipt.get('id') != 'arcade.shovey-player' or receipt.get('entry') != 'main.lua' or receipt.get('island_bundled') is not False:
        raise ValueError('Browser release identity differs')
    if version is not None and receipt.get('version') != version:
        raise ValueError('Browser build names another version')
    if revision is not None and receipt.get('revision') != revision:
        raise ValueError('The web build receipt names another revision')
    files = receipt.get('files')
    if not isinstance(files, dict) or not files or 'index.html' not in files or 'index.js' not in files:
        raise ValueError('Browser release has no artifact manifest')
    deployed = receipt.get('deployment_files', files)
    if not isinstance(deployed, dict):
        raise ValueError('Invalid deployed browser manifest')
    found = {p.relative_to(folder).as_posix() for p in folder.rglob('*') if p.is_file()} - {'build.json'}
    if found != set(deployed):
        raise ValueError('Browser output differs from build.json: ' + ', '.join(sorted(found ^ set(deployed))))
    for name, record in deployed.items():
        file_name(name)
        if record != file_record(folder / name):
            raise ValueError(f'Released site assets do not match build.json: {name}')
    if 'deployment_files' in receipt or 'data_package' in receipt:
        check_transport(folder, files, deployed, file_name(receipt.get('data_package')))
    return receipt


def check_transport(folder, files, deployed, name):
    """Bind the split package and renamed native factory to the original build."""
    if name not in deployed or not name.endswith('-native-module.data.json'):
        raise ValueError('Invalid Pages data package')
    package = name.removesuffix('.json')
    base = package.removesuffix('.data')
    factory, core = base + '.mjs', base + '-core.mjs'
    if package not in files or factory not in files or factory not in deployed or core in files:
        raise ValueError('Missing original Pages artifacts')
    expected = dict(files)
    original = expected.pop(package)
    expected[core] = expected.pop(factory)
    expected[factory] = deployed[factory]
    expected[name] = deployed[name]
    manifest = json.loads((folder / name).read_text())
    pieces = manifest.get('chunks')
    if manifest.get('format') != 1 or not isinstance(pieces, list) or not pieces:
        raise ValueError('Invalid Pages data manifest')
    digest = hashlib.sha256()
    size = 0
    for index, piece in enumerate(pieces):
        chunk = f'{package}.part-{index:04d}'
        if chunk not in deployed or piece.get('name') != chunk or not 0 < deployed[chunk]['bytes'] <= 16 * 1024 * 1024:
            raise ValueError('Invalid Pages chunk')
        expected[chunk] = dict(bytes=piece.get('size'), sha256=piece.get('sha256'))
        with (folder / chunk).open('rb') as stream:
            while block := stream.read(1024 * 1024):
                digest.update(block)
                size += len(block)
    if (expected != deployed or original != dict(bytes=size, sha256=digest.hexdigest()) or
            original != dict(bytes=manifest.get('size'), sha256=manifest.get('sha256'))):
        raise ValueError('Pages transport differs from original release')
