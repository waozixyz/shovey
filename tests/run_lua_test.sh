#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-lua-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

# Bound compiler fan-out per test when multiple suites share the host.
export ZIRAN_BUILD_JOBS=${ZIRAN_BUILD_JOBS-2}

# LUA_TEST_FORMS picks what runs: the ZX image, the native program or both.
forms=${LUA_TEST_FORMS:-zx native}
[ "$forms" != both ] || forms="zx native"
case $forms in zx | native | "zx native") ;; *) echo "LUA_TEST_FORMS: zx, native or both" >&2; exit 2 ;; esac

# Entity reads the active profile even for an expected guest. Keep each
# queue run independent of both the device and the other test form.
run_test() {
    if [ "$test" = completion_queue ]; then
        data=$(mktemp -d "$work/profile.XXXXXXXX")
        ENTITY_DATA="$data/entity" ARCADE_DATA="$data/arcade" XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$data" "$@"
    else
        "$@"
    fi
}

for test do
    if [ "$test" = solver_test ]; then
        python3 tests/solver_search_test.py --output "$work/solver-route.json"
        export SHOVEY_SOLVER_ROUTE_FILE="$work/solver-route.json"
    fi
    case $forms in *zx*) run_test ./scripts/ziran.sh run "tests/$test.lua" ;; esac
    case $forms in *native*)
        ./scripts/ziran.sh build "tests/$test.lua" --target native -o "$work/$test"
        run_test "$work/$test" ;;
    esac
done
