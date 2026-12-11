#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")/.."
exec ./scripts/ziran.sh run tests/completion_path_behavior.lua
