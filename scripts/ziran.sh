#!/bin/sh
# Use the current compiler; dependencies are restored with ziran install.
set -eu
unset MAKEFLAGS MFLAGS MAKEOVERRIDES
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
if [ -n "${ZIRAN:-}" ] && [ ! "$ZIRAN" -ef "$root/scripts/ziran.sh" ]; then
    exec "$ZIRAN" "$@"
fi
parent=$root
while [ "$parent" != / ]; do
    parent=$(dirname "$parent")
    if [ -x "$parent/ziran" ] && [ -d "$parent/src/compiler" ]; then
        exec "$parent/ziran" "$@"
    fi
done
if [ "$#" -eq 1 ] && [ "$1" = install ]; then
    exec python3 scripts/toolchain.py --install
fi
tool=$(python3 scripts/toolchain.py)
exec "$tool" "$@"
