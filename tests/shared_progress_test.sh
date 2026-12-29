#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
exec sh "$root/tests/run_lua_test.sh" shared_progress_behavior best_moves_behavior guest_transition account_idle
