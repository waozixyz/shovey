#!/bin/sh
# Use the current compiler; dependencies are restored with ziran install.
set -eu
unset MAKEFLAGS MFLAGS MAKEOVERRIDES
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
if [ -n "${ZIRAN:-}" ] && [ ! "$ZIRAN" -ef "$root/scripts/ziran.sh" ]; then
    exec "$ZIRAN" "$@"
fi
if [ -x "$root/../../ziran/ziran/ziran" ]; then
    exec "$root/../../ziran/ziran/ziran" "$@"
fi
if [ "$#" -eq 1 ] && [ "$1" = install ]; then
    exec python3 scripts/toolchain.py --install
fi
tool=$(python3 scripts/toolchain.py)
exec "$tool" "$@"
