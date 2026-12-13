#!/usr/bin/env python3
"""Run F-Droid's real build of this commit with the current recipe.

Actions checks this commit out at WORKSPACE/build/xyz.waozi.shovey inside
F-Droid's builder image. F-Droid resets and cleans that checkout, so this
refuses to run anywhere else. The unsigned APK lands in WORKSPACE/tmp.
"""
import json
import os
import re
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
APP_ID = 'xyz.waozi.shovey'
NODE_VERSION = '22.23.5'
NODE_SHA256 = 'cdeb8670a0c81f51b4dc4ac61919f9b1ad917b304bf8221eb939570663d240f8'


def current_recipe(commit, version, version_code):
    from fdroidserver import metadata

    # Keep published entries tied to their original build dependencies.
    app = metadata.parse_metadata(ROOT / 'packaging/fdroid/metadata' / (APP_ID + '.yml'))
    build = app['Builds'][-1]
    node_home = f'/opt/shovey-node-v{NODE_VERSION}'
    node_url = f'https://nodejs.org/dist/v{NODE_VERSION}/node-v{NODE_VERSION}-linux-x64.tar.xz'
    build.update(versionName=version, versionCode=version_code, commit=commit)
    build['sudo'] += [
        'apt-get install -y --no-install-recommends ca-certificates curl openjdk-21-jdk-headless xz-utils',
        'node_archive=$(mktemp)',
        'trap \'rm -f "$node_archive"\' EXIT',
        f'curl --fail --show-error --silent --location --retry 3 {node_url} -o "$node_archive"',
        f'printf \'%s  %s\\n\' {NODE_SHA256} "$node_archive" | sha256sum --check -',
        f'install -d -m 0755 {node_home}',
        f'tar --no-same-owner -xJf "$node_archive" -C {node_home} --strip-components=1',
    ]
    build['build'] = [
        'export JAVA_HOME="/usr/lib/jvm/java-21-openjdk-$(dpkg --print-architecture)"',
        f'export PATH="{node_home}/bin:$JAVA_HOME/bin:$PATH"',
        'export ZIRAN="$(python3 scripts/toolchain.py --install)"',
        'test -x "$ZIRAN"',
        # Only the legacy release recipes need the retired Kryon URL remapped.
        'make android-fdroid',
    ]
    app.update(Builds=[build], CurrentVersion=version, CurrentVersionCode=version_code)
    for field in ('Binaries', 'AllowedAPKSigningKeys'):
        app.pop(field, None)
    return app


def main():
    workspace = Path.cwd().resolve()
    if os.environ.get('GITHUB_ACTIONS') != 'true' or ROOT != workspace / 'build' / APP_ID:
        raise SystemExit('Refusing to reset an ordinary checkout; run the F-Droid workflow')
    if (ROOT / 'ziran.local.toml').exists() or (ROOT / 'build').exists():
        raise SystemExit('F-Droid must build the committed sources without overrides or caches')
    for name in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS',
                 'ZIRAN', 'ZIRAN_PROJECT_ROOT', 'XDG_CACHE_HOME'):
        os.environ.pop(name, None)
    run = lambda *args, **kwargs: subprocess.run(args, check=True, text=True, **kwargs)
    run('git', 'config', '--global', '--add', 'safe.directory', str(ROOT))
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    version = re.search(r'^## \[([0-9.]+)\]', (ROOT / 'src/CHANGELOG.md').read_text(), re.M)[1]
    # version.json holds the Android version code (scripts/update_version.sh).
    release = json.loads((ROOT / 'version.json').read_text())
    if release['version'] != version:
        raise SystemExit(f'version.json names Shovey {release["version"]}, not {version}: run scripts/update_version.sh')
    from fdroidserver import metadata
    version_code = release['version_code']
    app = current_recipe(commit, version, version_code)
    build = app['Builds'][0]
    # F-Droid's builder runs the recipe's sudo commands as root; so does this job.
    run('bash', '-e', '-u', '-o', 'pipefail', '-x', '-c', '; '.join(build['sudo']),
        env=dict(os.environ, DEBIAN_FRONTEND='noninteractive'))
    (workspace / 'metadata').mkdir(exist_ok=True)
    metadata.write_metadata(workspace / 'metadata' / (APP_ID + '.yml'), app)
    (workspace / 'build' / ('.fdroidvcs-' + APP_ID)).write_text('git https://github.com/waozixyz/shovey.git\n')
    (workspace / 'config.yml').write_text('sdk_path: /opt/android-sdk\n')
    run('fdroid', 'build', '--verbose', '--test', '--no-refresh', '--no-tarball', '--scan-binary',
        f'{APP_ID}:{version_code}', cwd=workspace)
    apk = workspace / 'tmp' / f'{APP_ID}_{version_code}.apk'
    if not apk.is_file():
        raise SystemExit('F-Droid did not produce the expected unsigned APK')
    print('F-Droid built', apk, 'from', commit, flush=True)


if __name__ == '__main__':
    main()
