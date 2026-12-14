#!/usr/bin/env python3
"""Build the current commit with F-Droid, or render its submission metadata.

CI uses F-Droid's disposable checkout in its official builder image. Local
runs require an explicit, disposable workspace outside the source checkout.
F-Droid itself obtains, resets, scans and builds the committed sources there.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
APP_ID = 'xyz.waozi.shovey'


def prepare_local_source(workspace, app, commit):
    from fdroidserver import common

    # fdroidserver reads SOURCE_DATE_EPOCH before prepare_source() creates a
    # first checkout. Prepare that same checkout with its own VCS implementation.
    previous = Path.cwd()
    try:
        os.chdir(workspace)
        common.get_config()
        common.getvcs(app['RepoType'], app['Repo'], f'build/{APP_ID}').gotorevision(commit)
    finally:
        os.chdir(previous)


def current_recipe(commit, version, version_code):
    from fdroidserver import metadata
    import yaml

    app = metadata.parse_metadata(ROOT / 'packaging/fdroid/metadata' / (APP_ID + '.yml'))
    build = metadata.Build(yaml.safe_load((ROOT / 'packaging/fdroid/build.yml').read_text()))
    build.update(versionName=version, versionCode=version_code, commit=commit)
    app.update(Builds=[build], CurrentVersion=version, CurrentVersionCode=version_code)
    return app


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--metadata', type=Path, help='Write submission metadata without building')
    parser.add_argument('--local-workspace', type=Path, help='Disposable F-Droid build workspace outside the project')
    parser.add_argument('--sdk', type=Path, help='Local SDK containing the recipe\'s exact Android tools')
    parser.add_argument('--node-home', type=Path, help='Verified Node.js 22.23.5 distribution for local builds')
    args = parser.parse_args()
    run = lambda *command, **kwargs: subprocess.run(command, check=True, text=True, **kwargs)
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    release = json.loads((ROOT / 'version.json').read_text())
    version = re.search(r'^## \[([0-9.]+)\]', (ROOT / 'src/CHANGELOG.md').read_text(), re.M)[1]
    if release['version'] != version:
        raise SystemExit('version.json and CHANGELOG disagree: run scripts/update_version.sh')
    from fdroidserver import metadata
    version_code = release['version_code']
    app = current_recipe(commit, version, version_code)
    if args.metadata:
        metadata.write_metadata(args.metadata, app)
        print('Wrote F-Droid submission metadata for', commit, 'to', args.metadata)
        return

    if args.local_workspace:
        workspace = args.local_workspace.expanduser().resolve()
        if workspace == ROOT or workspace in ROOT.parents or ROOT in workspace.parents:
            raise SystemExit('Local F-Droid workspace must be outside the project')
        marker = workspace / '.shovey-fdroid-workspace'
        if workspace.exists() and any(workspace.iterdir()) and (
                not marker.is_file() or marker.read_text().strip() != str(ROOT)):
            raise SystemExit('Refusing to reuse a directory not created for this project\'s F-Droid build')
        if not args.sdk:
            raise SystemExit('--local-workspace requires --sdk with the recipe\'s exact Android tools')
        if not args.node_home:
            raise SystemExit('--local-workspace requires --node-home with verified Node.js 22.23.5')
        node_home = args.node_home.expanduser().resolve()
        if subprocess.check_output([node_home / 'bin/node', '--version'], text=True).strip() != 'v22.23.5':
            raise SystemExit('Local F-Droid builds require Node.js 22.23.5')
        os.environ['SHOVEY_BUILD_NODE_HOME'] = str(node_home)
        sdk = args.sdk.expanduser().resolve()
        for part in ('ndk/28.2.13676358', 'build-tools/36.0.0', 'platforms/android-36/android.jar', 'cmake/3.22.1'):
            if not (sdk / part).exists():
                raise SystemExit(f'Missing required SDK component: {sdk / part}')
        if sorted(p.name for p in (sdk / 'build-tools').iterdir()) != ['36.0.0'] or sorted(
                p.name for p in (sdk / 'platforms').iterdir()) != ['android-36']:
            raise SystemExit('Use an SDK root selecting only build-tools 36.0.0 and android-36')
        if subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=ROOT, text=True).strip():
            raise SystemExit('Commit the source changes before building them with F-Droid')
        workspace.mkdir(parents=True, exist_ok=True)
        marker.write_text(str(ROOT) + '\n')
        # F-Droid local builds skip sudo. Dependencies must already be installed;
        # the unchanged recipe explicitly checks its pinned Node and Java below.
    else:
        workspace = Path.cwd().resolve()
        if os.environ.get('GITHUB_ACTIONS') != 'true' or ROOT != workspace / 'build' / APP_ID:
            raise SystemExit('Refusing to reset an ordinary checkout; use the F-Droid workflow or --local-workspace')
        if (ROOT / 'ziran.local.toml').exists() or (ROOT / 'build').exists():
            raise SystemExit('F-Droid must build committed sources without overrides or caches')
        sdk = Path('/opt/android-sdk')
        os.environ.pop('SHOVEY_BUILD_NODE_HOME', None)
        run('git', 'config', '--global', '--add', 'safe.directory', str(ROOT))
        run('bash', '-e', '-u', '-o', 'pipefail', '-x', '-c', '; '.join(app['Builds'][0]['sudo']),
            env=dict(os.environ, DEBIAN_FRONTEND='noninteractive'))
        (workspace / 'build' / ('.fdroidvcs-' + APP_ID)).write_text('git https://github.com/waozixyz/shovey.git\n')

    for name in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY', 'DBUS_SESSION_BUS_ADDRESS',
                 'ZIRAN', 'ZIRAN_PROJECT_ROOT', 'XDG_CACHE_HOME', 'ANDROID_NDK_HOME'):
        os.environ.pop(name, None)
    os.environ.update(ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk), HARMONY_DESKTOP_RECOVERY='0')
    if args.local_workspace:
        (workspace / 'tmp').mkdir(exist_ok=True)
        os.environ.update(XDG_CACHE_HOME=str(workspace / 'cache'),
                          npm_config_cache=str(workspace / 'cache/npm'),
                          TMPDIR=str(workspace / 'tmp'))
    # This rebuild is unsigned. Submitted metadata retains the public binary URL
    # and certificate pin so F-Droid can verify the separately signed release.
    for field in ('Binaries', 'AllowedAPKSigningKeys'):
        app.pop(field, None)
    (workspace / 'metadata').mkdir(exist_ok=True)
    metadata.write_metadata(workspace / 'metadata' / (APP_ID + '.yml'), app)
    import yaml
    (workspace / 'config.yml').write_text(yaml.safe_dump({'sdk_path': str(sdk),
        'ndk_paths': {'28.2.13676358': str(sdk / 'ndk/28.2.13676358')}}))
    if args.local_workspace:
        print('Preparing F-Droid source checkout for', commit, flush=True)
        prepare_local_source(workspace, app, commit)
    apk = workspace / 'tmp' / f'{APP_ID}_{version_code}.apk'
    apk.unlink(missing_ok=True)
    run('fdroid', 'build', '--verbose', '--test', '--no-refresh', '--no-tarball', '--scan-binary',
        f'{APP_ID}:{version_code}', cwd=workspace)
    if not apk.is_file():
        raise SystemExit('F-Droid did not produce the expected unsigned APK')
    print('F-Droid built', apk, 'from', commit, flush=True)


if __name__ == '__main__':
    main()
