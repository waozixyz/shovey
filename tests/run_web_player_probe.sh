#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-web-player.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=scripts python3 - "$work/assets" <<'PY'
from hashlib import file_digest
import json
from pathlib import Path
import sys
from player_assets import APP, public_assets, stage

assets = Path(sys.argv[1])
stage(assets)
inventory = []
for path in sorted({APP / path for path in public_assets()}):
    with path.open("rb") as source:
        inventory.append({"path": path.relative_to(APP).as_posix(),
                          "bytes": path.stat().st_size,
                          "sha256": file_digest(source, "sha256").hexdigest()})
(assets / "test-asset-hashes.json").write_text(json.dumps(inventory))
PY
mkdir "$work/web"
ZIRAN_WEB_ASSETS="$work/assets" ./scripts/ziran.sh build tests/web_player_probe.lua --target web -o "$work/web/index"
status=0
for test do
    if [ "$test" = web_offline_guest ]; then
        WEB_PLAYER_PROBE="$work/web" WEB_REFUSE_TEMPORARY=1 node tests/web_level_results_test.mjs || status=1
    elif [ "$test" = web_pending_profile ]; then
        WEB_PLAYER_PROBE="$work/web" WEB_PENDING_PROFILE=1 node tests/web_level_results_test.mjs || status=1
    elif [ "$test" = web_profile_storage_failure ]; then
        WEB_PLAYER_PROBE="$work/web" WEB_FAIL_STORAGE=1 node tests/web_profile_test.mjs || status=1
    else
        WEB_PLAYER_PROBE="$work/web" node "tests/$test.mjs" || status=1
    fi
done
exit "$status"
