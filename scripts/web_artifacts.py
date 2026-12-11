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
    return receipt
