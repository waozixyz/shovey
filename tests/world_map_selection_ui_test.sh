#!/bin/sh
# Current player plus a separate observational probe, on a private display.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
exec env -u DISPLAY -u XAUTHORITY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS \
    -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy \
    timeout 240s xvfb-run -a -n 400 -s '-screen 0 2560x1400x24' \
    python3 tests/world_map_selection_ui_test.py "$@"
