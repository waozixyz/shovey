#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-lua-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

# LUA_TEST_FORMS picks what runs: the ZX image, the native program or both.
forms=${LUA_TEST_FORMS:-zx native}
[ "$forms" != both ] || forms="zx native"
case $forms in zx | native | "zx native") ;; *) echo "LUA_TEST_FORMS: zx, native or both" >&2; exit 2 ;; esac

for test do
    if [ "$test" = solver_test ]; then
        python3 tests/solver_search_test.py --output "$work/solver-route.json"
        export SHOVEY_SOLVER_ROUTE_FILE="$work/solver-route.json"
    fi
    case $forms in *zx*) ./scripts/ziran.sh run "tests/$test.lua" ;; esac
    case $forms in *native*)
        ./scripts/ziran.sh build "tests/$test.lua" --target native -o "$work/$test"
        "$work/$test" ;;
    esac
done
