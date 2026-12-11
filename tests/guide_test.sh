#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ "${1:-}" = --fixture ]; then
    cd "$root"
    SHOVEY_FIXTURE_LEVEL=${2:?usage: guide_test.sh --fixture LEVEL} exec ./scripts/ziran.sh run tests/guide_fixture.lua
fi
exec sh "$root/tests/run_lua_test.sh" guide_behavior
