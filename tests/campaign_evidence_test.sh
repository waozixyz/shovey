#!/bin/sh
# Offline integration with the sibling Mesh checkout and its built liboqs.
set -eu
cd -- "$(dirname -- "$0")/.."
fixtures=$(mktemp -d "${TMPDIR:-/tmp}/shovey-evidence.XXXXXXXX")
trap 'rm -rf "$fixtures"' EXIT
python3 -B scripts/game_maps.py --approved levels/approved.json --source-version local > "$fixtures/fixture-maps.json"
./scripts/ziran.sh run tests/campaign_evidence.lua > "$fixtures/evidence.jsonl"
python3 - "$fixtures" <<'PY'
import json
from pathlib import Path
import sys

folder = Path(sys.argv[1])
maps = json.loads((folder / 'fixture-maps.json').read_text())['maps']
with (folder / 'evidence.jsonl').open() as proofs:
    for board, line in zip(maps, proofs, strict=True):
        proof = json.loads(line)
        if (proof['level'] != board['level'] or proof['map_hash'] != board['map_hash']
                or proof['evidence_complete'] is not True):
            raise SystemExit(f"Invalid or incomplete proof for level {board['level']}")
print(f'Checking {len(maps)} complete campaign proofs with Mesh')
PY
cd ../mesh-server
prefix="$PWD/build/liboqs/install"
CGO_CFLAGS="-I$prefix/include" CGO_LDFLAGS="-L$prefix/lib -loqs" \
    SHOVEY_EVIDENCE_FIXTURES="$fixtures" go test -mod=readonly -p 1 -count=1 \
    ./internal/server -run '^TestGameEvidenceActualCapturedRoutes$'
