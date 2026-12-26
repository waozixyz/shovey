#!/bin/sh
# Verify Entity's durable guest queue with a real Shovey completion across restarts.
set -eu
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS
export HARMONY_DESKTOP_RECOVERY=0
cd -- "$(dirname -- "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-queue.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
./scripts/ziran.sh build tests/completion_queue.lua --target native -o "$work/queue"
mkdir "$work/data"
export HOME="$work/data" XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/data" XDG_CACHE_HOME="$work/data"
export ARCADE_DATA="$work/data/arcade" ENTITY_DATA="$work/data/entity"
first=$("$work/queue")
second=$("$work/queue")
case $first in pending[[:space:]]*) ;; *) echo "Expected a new pending proof, got $first" >&2; exit 1 ;; esac
if [ "$second" != "done${first#pending}" ]; then
    echo "Guest proof changed across restart ($first, $second)" >&2
    exit 1
fi
echo 'Guest completion retained across restart and wrong-owner request rejected'
