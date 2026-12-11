"""Verify the current import command with exports from the Lua editor."""
import json
import os
from pathlib import Path
import subprocess
import tempfile


root = Path(__file__).resolve().parents[1]
compiler = root / "scripts/ziran.sh"
source = "tools/levels/import_edits.lua"
with tempfile.TemporaryDirectory(prefix="shovey-import-") as tmp:
    work = Path(tmp)
    original_path = work / "classic.json"
    binary = work / "import-edits"
    subprocess.run([compiler, "run", "tests/import_behavior.lua"], cwd=root,
                   env=dict(os.environ, SHOVEY_IMPORT_TEST_DIR=tmp), check=True)
    subprocess.run([compiler, "build", source, "--target", "native", "-o", binary], cwd=root, check=True)
    original_bytes = original_path.read_bytes()
    original = json.loads(original_bytes)["levels"]
    exported = json.loads((work / "edits.json").read_text())["levels"]

    for command in ([compiler, "run", source, "--"], [binary]):
        def apply(export, *flags):
            original_path.write_bytes(original_bytes)
            return subprocess.run([*command, "--no-generate", "--levels", work, *flags, work / export],
                                  cwd=root, capture_output=True, text=True)

        for export, reason in (("invalid.json", "route does not win"), ("wrong-format.json", "expected a Shovey Editor export")):
            failure = apply(export)
            assert failure.returncode and reason in failure.stderr, failure.stderr
            assert original_path.read_bytes() == original_bytes

        for export, flags, added in (("edits.json", (), 1), ("edits.json", ("--append",), 2), ("shared.json", (), 1)):
            result = apply(export, *flags)
            assert result.returncode == 0, result.stderr
            document = json.loads(original_path.read_bytes())
            levels = document["levels"]
            assert len(levels) == len(original) + added and levels[0] == original[0] and levels[2] == original[2]
            assert [level["number"] for level in levels] == list(range(1, len(levels) + 1))
            assert levels[-1]["cells"] == exported[1]["cells"] and levels[-1]["solution"] == exported[1]["route"]
            if export == "edits.json" and not flags:
                assert levels[1]["cells"] == exported[0]["cells"] and levels[1]["solution"] == exported[0]["route"]
            else:
                assert levels[1] == original[1]
            if flags:
                assert levels[3]["cells"] == exported[0]["cells"]

print("Import: byte-exact round trip, proven editor replacements and appends, shared collection and atomic refusal passed")
