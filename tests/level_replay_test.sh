#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")/.."
exec ./scripts/ziran.sh run tests/level_replay_behavior.lua
