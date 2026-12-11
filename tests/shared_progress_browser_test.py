#!/usr/bin/env python3
"""Exercise Shovey's current record adapter against real browser IDBFS."""
import os
from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
env = dict(os.environ, EMCC_CORES="1", HARMONY_DESKTOP_RECOVERY="0")
for key in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "DBUS_SESSION_BUS_ADDRESS", "SESSION_MANAGER", "GDK_DISPLAY"):
    env.pop(key, None)
with tempfile.TemporaryDirectory(prefix="shovey-progress-browser-") as tmp:
    output = Path(tmp) / "web"
    output.mkdir()
    subprocess.run(["./scripts/ziran.sh", "build", "tests/shared_progress_browser.lua", "--target", "web",
                    "-o", str(output / "index")], cwd=ROOT, env=env, check=True)
    subprocess.run(["node", "tests/shared_progress_browser_test.mjs", str(output)], cwd=ROOT, env=env, check=True)
