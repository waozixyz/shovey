#!/bin/sh
# Compare the title's kept buttons with buttons drawn anew.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-title.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
./scripts/ziran.sh build tests/title_pictures.lua --sdk-from main.lua --target native -o "$work/title"
env -u WAYLAND_DISPLAY SDL_AUDIODRIVER=dummy LP_NUM_THREADS=1 XDG_DATA_HOME="$work/data" \
    timeout 120s xvfb-run -a "$work/title"
