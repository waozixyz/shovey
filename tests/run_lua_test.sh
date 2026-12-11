#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-lua-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

for test do
    ./scripts/ziran.sh run "tests/$test.lua"
    ./scripts/ziran.sh build "tests/$test.lua" --target native -o "$work/$test"
    "$work/$test"
done
