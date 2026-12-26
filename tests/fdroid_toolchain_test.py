"""Check the SDK layout and the cache mode used by F-Droid's runner."""
import json
from pathlib import Path
import os
import sys
import tempfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import toolchain

pins = json.loads(toolchain.MANIFEST.read_text())
for package, folder in toolchain.PARTS.items():
    assert len(pins['support'][package]) == 40, package
    assert toolchain.provider_path(ROOT, package) == ROOT / folder
assert toolchain.provider_path(ROOT, 'ziran/zx-runner') == ROOT / 'zx-runner'
with tempfile.TemporaryDirectory() as cache, patch.dict(os.environ, XDG_CACHE_HOME=cache):
    previous = os.umask(0o002)
    try:
        toolchain.prepare_compiler_cache()
        toolchain.prepare_compiler_cache()
        assert (Path(cache) / 'ziran').stat().st_mode & 0o777 == 0o700
    finally:
        os.umask(previous)
