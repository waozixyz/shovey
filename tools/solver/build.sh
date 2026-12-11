#!/bin/sh
# Build the app's C search with its production Lua rules and current runtime.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$root"
exec ./scripts/ziran.sh build solve.lua --target native -o build/shovey-solve-classic
