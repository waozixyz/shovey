#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")/.."
./scripts/ziran.sh run tests/pending_wins.lua
./scripts/ziran.sh run tests/win_storage.lua
./scripts/ziran.sh run tests/coin_recovery.lua
./scripts/ziran.sh run tests/result_sync.lua
exec ./scripts/ziran.sh run tests/completion_path_behavior.lua
