#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")/.."
./scripts/ziran.sh run tests/pending_wins.lua
exec ./scripts/ziran.sh run tests/completion_path_behavior.lua
