#!/bin/sh
# Use the current compiler; dependencies are restored with ziran install.
set -eu
unset MAKEFLAGS MFLAGS MAKEOVERRIDES
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
if [ -n "${ZIRAN:-}" ]; then
    exec "$ZIRAN" "$@"
fi
parent=$root
while [ "$parent" != / ]; do
    parent=$(dirname "$parent")
    if [ -x "$parent/ziran" ] && [ -d "$parent/src/compiler" ]; then
        exec "$parent/ziran" "$@"
    fi
done
exec ziran "$@"
