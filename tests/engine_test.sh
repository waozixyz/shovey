#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
sh tests/run_lua_test.sh classic_behavior checkpoint_cells fish_layers rules_behavior json_behavior campaign_frames editor_behavior secret_behavior
# Every move of every solution, with the levels shared by four runs.
parts=
for part in 0 1 2 3; do
    SHOVEY_MOVE_PARTS=4 SHOVEY_MOVE_PART=$part sh tests/run_lua_test.sh move_changes &
    parts="$parts $!"
done
for part in $parts; do wait "$part"; done
sh tests/editor_field_test.sh
sh tests/editor_sharing_test.sh
PYTHONDONTWRITEBYTECODE=1 python3 tests/import_test.py
