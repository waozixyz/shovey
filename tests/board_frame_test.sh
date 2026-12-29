#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-frame.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
export HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy LP_NUM_THREADS=1
./scripts/ziran.sh build tests/board_frame_pictures.lua --sdk-from main.lua --target native -o "$work/frame"
HOME="$work" XDG_DATA_HOME="$work/data" timeout 90s xvfb-run -a "$work/frame"
