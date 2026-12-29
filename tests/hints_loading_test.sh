#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SHOVEY_TEST_MINI=1 sh "$root/tests/run_lua_test.sh" hints_loading_test
SHOVEY_TEST_ANDROID_GUEST=1 sh "$root/tests/run_lua_test.sh" hints_loading_test
exec sh "$root/tests/run_lua_test.sh" hints_behavior hints_loading_test
