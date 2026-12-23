"""Pinned UCRT64 development inputs and the actual PE runtime closure."""
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'packaging/windows/dependencies.json'
SYSTEM = set('advapi32 avrt bcrypt cabinet cfgmgr32 comctl32 comdlg32 crypt32 d3d11 dbghelp dnsapi dwmapi dwrite gdi32 imm32 iphlpapi kernel32 ksuser msvcrt mswsock ncrypt normaliz ntdll ole32 oleaut32 opengl32 powrprof propsys rpcrt4 secur32 setupapi shell32 shlwapi ucrtbase user32 userenv usp10 version winhttp wininet winmm wldap32 ws2_32 wsock32 wtsapi32'.split())


def sha256(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def fetch(records, packages):
    packages.mkdir(parents=True, exist_ok=True)
    for record in records:
        filename = Path(urlsplit(record['url']).path).name
        archive = packages / filename
        if not archive.is_file():
            pending = archive.with_suffix(archive.suffix + '.pending')
            subprocess.run(['curl', '--fail', '--location', '--silent', '--show-error',
                            '--retry', '6', '--retry-all-errors', '--connect-timeout', '20', '--max-time', '120',
                            record['url'], '-o', str(pending)], check=True)
            if sha256(pending) != record['sha256']:
                raise ValueError('Windows dependency checksum differs: ' + filename)
            pending.replace(archive)
        if sha256(archive) != record['sha256']:
            raise ValueError('Windows dependency checksum differs: ' + filename)


def prepare():
    pin = hashlib.sha256(MANIFEST.read_bytes()).hexdigest()
    cache = Path(os.environ.get('XDG_CACHE_HOME', str(Path.home() / '.cache')))
    root = cache / 'shovey/windows' / pin
    packages = root / 'packages'
    records = json.loads(MANIFEST.read_text())
    fetch(records, packages)
    marker = root / 'installed.sha256'
    if not marker.is_file() or marker.read_text().strip() != pin:
        for record in records:
            archive = packages / Path(urlsplit(record['url']).path).name
            # The official packages keep development inputs, runtime data and
            # redistribution licenses together under this one prefix.
            names = subprocess.check_output(['tar', '-tf', str(archive)], text=True)
            if any(name.startswith('ucrt64/') for name in names.splitlines()):
                subprocess.run(['tar', '-xf', str(archive), '-C', str(root),
                                '--wildcards', 'ucrt64/*'], check=True)
        marker.write_text(pin + '\n')
    resolver = root / 'pkg-config'
    prefix = root / 'ucrt64'
    resolver.write_text('#!/bin/sh\nunset PKG_CONFIG_PATH\n' +
        'export PKG_CONFIG_LIBDIR=' + shlex.quote(str(prefix / 'lib/pkgconfig') + ':' + str(prefix / 'share/pkgconfig')) + '\n' +
        'export PKG_CONFIG_SYSROOT_DIR=' + shlex.quote(str(root)) + '\n' +
        'exec ' + shlex.quote('pkg-config') + ' "$@"\n')
    resolver.chmod(0o755)
    return root, resolver


def prepare_compiler():
    manifest = ROOT / 'packaging/windows/compiler.json'
    pin = hashlib.sha256(manifest.read_bytes()).hexdigest()
    cache = Path(os.environ.get('XDG_CACHE_HOME', str(Path.home() / '.cache')))
    root = cache / 'shovey/windows-compiler' / pin
    records = json.loads(manifest.read_text())
    fetch(records, root / 'packages')
    marker = root / 'installed.sha256'
    if not marker.is_file() or marker.read_text().strip() != pin:
        for record in records:
            archive = root / 'packages' / Path(urlsplit(record['url']).path).name
            subprocess.run(['dpkg-deb', '-x', str(archive), str(root)], check=True)
        marker.write_text(pin + '\n')
    return root / 'usr/bin/x86_64-w64-mingw32-gcc-posix', root / 'usr/bin/x86_64-w64-mingw32-objdump'


def runtime_files(executable, root, objdump=None):
    """Resolve every non-system import recursively; no guessed DLL bundle."""
    available = {path.name.lower(): path for path in (root / 'ucrt64/bin').glob('*.dll')}
    objdump = objdump or os.environ.get('ZIRAN_WINDOWS_OBJDUMP', 'x86_64-w64-mingw32-objdump')
    queue, imports = [executable], {}
    while queue:
        current = queue.pop()
        headers = subprocess.check_output([objdump, '-p', str(current)], text=True)
        for name in re.findall(r'^\s*DLL Name:\s*(\S+)', headers, re.M):
            key = name.lower()
            if key in imports or key.removesuffix('.dll') in SYSTEM or key.startswith(('api-ms-win-', 'ext-ms-win-')):
                continue
            path = available.get(key)
            if path is None:
                raise ValueError(f'Missing Windows runtime {name}, required by {current.name}')
            imports[key] = path
            queue.append(path)
    files = [(path, Path(path.name)) for _, path in sorted(imports.items())]
    for directory in ('etc/fonts', 'etc/ssl', 'share/licenses'):
        for path in sorted((root / 'ucrt64' / directory).rglob('*')):
            if path.is_file():
                files.append((path, path.relative_to(root / 'ucrt64')))
    if not (root / 'ucrt64/etc/fonts/fonts.conf').is_file():
        raise ValueError('Windows font configuration is absent')
    return files


if __name__ == '__main__':
    root, _ = prepare()
    print(root)
