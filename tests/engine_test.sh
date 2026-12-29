#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
sh tests/run_lua_test.sh classic_behavior checkpoint_cells move_changes fish_layers rules_behavior campaign_frames editor_behavior secret_behavior
sh tests/editor_field_test.sh
sh tests/editor_sharing_test.sh
PYTHONDONTWRITEBYTECODE=1 python3 tests/import_test.py
