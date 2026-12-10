#!/bin/sh
# Build the current-tree Lua player. Signing and publication are separate.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
case ${1:-} in
    '') exec python3 "$root/scripts/player.py" android --release ;;
    gplay) exec python3 "$root/scripts/player.py" android --gplay ;;
    *) echo "usage: android-build.sh [gplay]" >&2; exit 2 ;;
esac
