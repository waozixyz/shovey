#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
test -f src/island/lua/island_guest.lua
python3 scripts/player.py island-package
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-island-guest.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
./scripts/ziran.sh build tests/island_guest_delivery.lua --sdk-from main.lua --target native -o "$work/guest"
env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
    -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 XDG_DATA_HOME="$work/data" \
    SHOVEY_LOCALDEV_ISLAND=1 SDL_AUDIODRIVER=dummy timeout 90s xvfb-run -a "$work/guest"
