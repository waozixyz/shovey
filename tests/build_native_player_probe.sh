#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
output=$1
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-native-probe.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
./scripts/ziran.sh build tests/web_player_probe.lua -o "$work/probe.zx"
./scripts/ziran.sh build "$work/probe.zx" --sdk-from tests/web_player_probe.lua --target native -o "$output"
python3 scripts/player_assets.py "$output"
