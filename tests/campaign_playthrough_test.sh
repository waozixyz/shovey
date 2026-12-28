#!/bin/sh
# Run from the repository root with the public portable assets ZIP.
set -eu
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
export HARMONY_DESKTOP_RECOVERY=0
w=$(mktemp -d "${TMPDIR:?}/shovey-play.XXXXXXXX")
trap 'rm -rf "$w"' EXIT
./scripts/ziran.sh build tests/campaign_playthrough.lua -o "$w/game.zx"
./scripts/ziran.sh build "$w/game.zx" --sdk-from tests/campaign_playthrough.lua --target native -o "$w/game"
python3 - "$w/game" "${1:-build/shovey-assets.zip}" <<'PY'
import shutil
import sys
from zipfile import ZipFile

with ZipFile(sys.argv[2]) as src, ZipFile(sys.argv[1], 'a') as out:
    assert not out.namelist() and 'levels/secret.json' not in src.namelist()
    out.comment = src.comment
    for name in src.namelist():
        with src.open(name) as source, out.open(name, 'w') as target:
            shutil.copyfileobj(source, target)
PY
cd "$w"
export HOME="$w/profile" SDL_AUDIODRIVER=dummy LANG=en_US.UTF-8
export XDG_DATA_HOME=$HOME/data XDG_CONFIG_HOME=$HOME/config XDG_CACHE_HOME=$HOME/cache ENTITY_DATA=$HOME/entity
mkdir -p "$XDG_DATA_HOME/love/arcade.shovey"
printf off > "$XDG_DATA_HOME/love/arcade.shovey/level-updates"
xvfb-run -a -n 481 timeout -k 5 600 stdbuf -oL ./game > play.log || { tail -10 play.log; exit 1; }
grep -Fx 'Completed campaign and returned to title' play.log || { tail -10 play.log; exit 1; }
count=$(grep -c '^Completed level ' play.log)
[ "$count" = 176 ] || { echo "Expected 176 wins, got $count"; exit 1; }
echo 'Won all 175 campaign levels and hidden level 29a'
