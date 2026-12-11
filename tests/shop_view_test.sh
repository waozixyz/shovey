#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
case ${1:-} in
    '') exec sh tests/run_lua_test.sh shop_view_test ;;
    --fixture) sh tests/run_lua_test.sh shop_view_test ;;
    --fixture-only) ;;
    *) echo 'Usage: tests/shop_view_test.sh [--fixture|--fixture-only]' >&2; exit 2 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-shop-raster.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
output=${SHOVEY_SHOP_FIXTURE_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/shovey-shop-images.XXXXXXXX")}
mkdir -p "$output"
./scripts/ziran.sh build tests/shop_raster_fixture.lua --sdk-from main.lua --target native -o "$work/raster"
for page in shop chest; do
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
        -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 XDG_DATA_HOME="$work/data" \
        SHOVEY_SHOP_FIXTURE="$page" SHOVEY_SHOP_READY="$work/$page.ready" \
        timeout 25s xvfb-run -a sh -eu -c '
            "$1" &
            player=$!
            trap '\''kill "$player" 2>/dev/null || :; wait "$player" 2>/dev/null || :'\'' EXIT
            until test -f "$SHOVEY_SHOP_READY"; do
                kill -0 "$player"
                sleep 0.1
            done
            import -window "Shovey shop fixture" "$2"
        ' sh "$work/raster" "$output/$page.png"
done
python3 - "$output" <<'PY'
from pathlib import Path
import sys
from PIL import Image

folder = Path(sys.argv[1])
with Image.open(folder / 'shop.png') as shop, Image.open(folder / 'chest.png') as chest:
    assert shop.size == chest.size == (320, 568)
    assert shop.tobytes() != chest.tobytes()
print(f'Shop and chest raster fixtures saved in {folder}')
PY
