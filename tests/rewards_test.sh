#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
exec sh "$root/tests/run_lua_test.sh" rewards_behavior rewards_sync_behavior
