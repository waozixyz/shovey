"""Exercise the current player's secret and Classic result handling."""
from pathlib import Path
import subprocess


root = Path(__file__).resolve().parents[1]
subprocess.run(["sh", "tests/run_lua_test.sh", "secret_results_behavior"], cwd=root, check=True)
