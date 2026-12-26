#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
case ${1:-} in
    '') exec sh tests/run_lua_test.sh theme_cache_test shop_view_test ;;
    --fixture) sh tests/run_lua_test.sh theme_cache_test shop_view_test ;;
    --fixture-only) ;;
    *) echo 'Usage: tests/shop_view_test.sh [--fixture|--fixture-only]' >&2; exit 2 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-shop-raster.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
output=${SHOVEY_SHOP_FIXTURE_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/shovey-shop-images.XXXXXXXX")}
mkdir -p "$output"
./scripts/ziran.sh build tests/shop_raster_fixture.lua --sdk-from main.lua --target native -o "$work/raster"
for page in shop hints missions wide claimed meadow meadow-wide; do
    env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
        -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy LP_NUM_THREADS=1 \
        XDG_DATA_HOME="$work/data-$page" \
        SHOVEY_SHOP_FIXTURE="$page" SHOVEY_SHOP_READY="$work/$page.ready" \
        timeout 25s xvfb-run -a -n 400 sh -eu -c '
            "$1" &
            player=$!
            trap '\''kill -KILL "$player" 2>/dev/null || :; wait "$player" 2>/dev/null || :'\'' EXIT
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
pictures = set()
for page in ('shop', 'hints', 'missions', 'wide', 'claimed', 'meadow', 'meadow-wide'):
    with Image.open(folder / f'{page}.png') as capture:
        assert capture.size == ((900, 500) if page in ('wide', 'meadow-wide') else (320, 568))
        pictures.add(capture.tobytes())
assert len(pictures) == 7
print(f'Shop, hints and Log-in missions raster fixtures saved in {folder}')
PY
