"""Check the SDK layout and the cache mode used by F-Droid's runner."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import toolchain

pins = json.loads(toolchain.MANIFEST.read_text())
for package, folder in toolchain.PARTS.items():
    assert len(pins['support'][package]) == 40, package
    assert toolchain.provider_path(ROOT, package) == ROOT / folder
assert toolchain.provider_path(ROOT, 'ziran/zx-runner') == ROOT / 'zx-runner'
steps = yaml.safe_load((ROOT / 'packaging/fdroid/build.yml').read_text())['build']
with tempfile.TemporaryDirectory() as cache:
    setup = steps[steps.index('trap \'rm -rf "$cache"\' EXIT') + 1:steps.index('export XDG_CACHE_HOME="$cache"')]
    subprocess.run(['sh', '-ec', 'umask 002\ncache=$1\n' + '\n'.join(setup), 'sh', cache], check=True)
    assert (Path(cache) / 'ziran').stat().st_mode & 0o777 == 0o700
