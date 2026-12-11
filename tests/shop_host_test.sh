#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sh tests/run_lua_test.sh shop_host_behavior
PYTHONDONTWRITEBYTECODE=1 python3 tests/shop_delivery_test.py
