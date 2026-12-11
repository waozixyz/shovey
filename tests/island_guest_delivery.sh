#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
test -f src/island/lua/island_guest.lua
if [ "$#" -eq 0 ]; then
    python3 scripts/player.py island-package
    set -- build/shovey-island.zx build/shovey-island.json
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-island-guest.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/source/build" "$work/source/assets/player"
cp -- "$1" "$work/source/build/shovey-island.zx"
cp -- "$2" "$work/source/build/shovey-island.json"
cp -- assets/player/shovey-island-logo.png "$work/source/assets/player/"
./scripts/ziran.sh build tests/island_guest_delivery.lua --sdk-from main.lua --target native -o "$work/guest"
cd "$work"
env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
    -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 XDG_DATA_HOME="$work/data" \
    SHOVEY_LOCALDEV_ISLAND=1 SHOVEY_ISLAND_FIXTURE="$work/source" SHOVEY_ISLAND_TEST_MODE="${3:-level-one}" \
    SDL_AUDIODRIVER=dummy timeout 300s xvfb-run -a -n 400 stdbuf -oL "$work/guest"
