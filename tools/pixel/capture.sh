#!/bin/sh
# Capture the Ziran window on a fresh virtual display.
set -eu
if [ "$#" -lt 2 ]; then
    echo 'usage: capture.sh ENTRY.lua OUTPUT.png [ARGUMENTS...]' >&2
    exit 2
fi
entry=$1
output=$2
shift 2
mkdir -p -- "$(dirname -- "$output")"
temporary=$(mktemp --suffix=.png "$(dirname -- "$output")/.shovey-art.XXXXXXXX")
trap 'rm -f -- "$temporary"' EXIT
export SHOVEY_ART_OUTPUT="$temporary"
env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
    HARMONY_DESKTOP_RECOVERY=0 xvfb-run -a -s '-screen 0 1800x1050x24' sh -c '
        export SHOVEY_ART_PRIVATE_DISPLAY="$DISPLAY"
        entry=$1
        shift
        exec ./scripts/ziran.sh run "$entry" -- "$@"
    ' capture "$entry" "$@"
test -s "$temporary"
mv -- "$temporary" "$output"
