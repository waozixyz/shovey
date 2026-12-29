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

build_web() {
    mkdir "$work/$1"
    ZIRAN_WEB_WAITS=0 ZIRAN_WEB_ASSETS="$work/assets" ./scripts/ziran.sh build "tests/$2.lua" --target web -o "$work/$1/index"
}

# SHOVEY_MOTO_WEB=1 sh tests/run_web_player_probe.sh web_level_results_test \
#     web_offline_guest web_pending_profile web_campaign_test
run_browser() {
    if [ "${SHOVEY_MOTO_WEB:-}" = 1 ]; then
        flock -w 600 "$HOME/.cache/harmony/moto.lock" node "$@"
    else
        node "$@"
    fi
}
status=0
for test do
    if [ "${SHOVEY_MOTO_WEB:-}" = 1 ]; then
        case "$test" in
            web_level_results_test|web_offline_guest|web_pending_profile|web_campaign_test) ;;
            *) echo "No Moto test for $test" >&2; exit 2 ;;
        esac
    fi
    if [ "$test" = web_campaign_test ]; then
        if [ ! -d "$work/campaign" ]; then build_web campaign campaign_playthrough; fi
        WEB_CAMPAIGN="$work/campaign" run_browser tests/web_campaign_test.mjs || status=1
        continue
    fi
    if [ ! -d "$work/web" ]; then build_web web web_player_probe; fi
    export WEB_PLAYER_PROBE="$work/web"
    case "$test" in
        web_offline_guest) WEB_REFUSE_TEMPORARY=1 run_browser tests/web_level_results_test.mjs || status=1 ;;
        web_pending_profile) WEB_PENDING_PROFILE=1 run_browser tests/web_level_results_test.mjs || status=1 ;;
        web_profile_storage_failure) WEB_FAIL_STORAGE=1 run_browser tests/web_profile_test.mjs || status=1 ;;
        *) run_browser "tests/$test.mjs" || status=1 ;;
    esac
done
exit "$status"
