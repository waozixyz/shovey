#!/bin/sh
# Shovey Island against a private Mesh node. Run it inside waozi/grants'
# private node, which owns the network namespace, node, dummy accounts and Dew:
#   cd ../grants && unshare -rn python3 -I tests/private_node.py --mesh <mesh> \
#     --practice-packs ~/.local/share/inbe/packages \
#     --then sh ../shovey/tests/island_node_delivery.sh
# ZIRAN names another compiler command.
set -eu
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS SESSION_MANAGER GDK_DISPLAY
export HARMONY_DESKTOP_RECOVERY=0
if ip route get 1.1.1.1 >/dev/null 2>&1; then
    echo "run inside the private node's network namespace" >&2
    exit 1
fi
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-island-node.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
${ZIRAN:-./scripts/ziran.sh} build tests/island_node_delivery.lua --target native -o "$work/island_node_delivery"
mkdir "$work/data"
HOME="$work/data" XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/data" XDG_CACHE_HOME="$work/data" \
    ARCADE_DATA="$work/data/arcade" ENTITY_DATA="$work/data/entity" \
    dbus-run-session -- "$work/island_node_delivery"
