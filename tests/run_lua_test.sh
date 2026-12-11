#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-lua-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

for test do
    if [ "$test" = solver_test ]; then
        python3 tests/solver_search_test.py --output "$work/solver-route.json"
        export SHOVEY_SOLVER_ROUTE_FILE="$work/solver-route.json"
    fi
    ./scripts/ziran.sh run "tests/$test.lua"
    ./scripts/ziran.sh build "tests/$test.lua" --target native -o "$work/$test"
    "$work/$test"
done
