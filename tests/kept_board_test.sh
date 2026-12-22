#!/bin/sh
# Compare boards drawn from kept layers with boards drawn cell by cell, all levels.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-kept-board.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
./scripts/ziran.sh build tests/kept_board_pictures.lua --sdk-from main.lua --target native -o "$work/boards"
parts=4
for part in 0 1 2 3; do
    env -u WAYLAND_DISPLAY SDL_AUDIODRIVER=dummy LP_NUM_THREADS=1 XDG_DATA_HOME="$work/data-$part" \
        SHOVEY_BOARD_PARTS=$parts SHOVEY_BOARD_PART=$part \
        timeout 300s xvfb-run -a "$work/boards" > "$work/$part.log" 2>&1 &
done
wait
status=0
for part in 0 1 2 3; do
    grep "Kept boards match" "$work/$part.log" || { cat "$work/$part.log"; status=1; }
done
exit "$status"
