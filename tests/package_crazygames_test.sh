set -eu

root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/shovey-package-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
source="$work/source"
output="$work/shovey-crazygames.zip"
revision=$(git -C "$root" rev-parse HEAD)

mkdir -p "$source"
python3 - "$root" "$source" "$revision" <<'PYTHON'
import sys,json,hashlib
from pathlib import Path
root,source,revision=Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3]
page=(root/'site/index.html').read_text().replace('__SHOVEY_RUNTIME_ENTRY__','runtime-fixture-index.js')
(source/'index.html').write_text(page)
for name in ('index.js','runtime-fixture-index.js','runtime-fixture-index-native-module.mjs','runtime-fixture-index-native-module.wasm','runtime-fixture-index-native-module.data','runtime-fixture-index-web.zx','title-landscape.jpg','title-portrait.jpg','logo.png','icon-192.png','manifest.webmanifest'):
 (source/name).write_text(name)
files={p.name:dict(bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()) for p in source.iterdir()}
(source/'build.json').write_text(json.dumps(dict(id='arcade.shovey-player',entry='main.lua',island_bundled=False,revision=revision,files=files)))
PYTHON

cd "$root"
python3 scripts/package_crazygames.py --source "$source" --output "$output"
listing=$(unzip -Z1 "$output")
expected='icon-192.png
index.html
index.js
logo.png
manifest.webmanifest
runtime-fixture-index-native-module.data
runtime-fixture-index-native-module.mjs
runtime-fixture-index-native-module.wasm
runtime-fixture-index-web.zx
runtime-fixture-index.js
title-landscape.jpg
title-portrait.jpg'
[ "$listing" = "$expected" ]
unzip -t "$output" | grep -q 'No errors detected'
page=$(unzip -p "$output" index.html)
! printf '%s' "$page" | grep -q 'https://'
! printf '%s' "$page" | grep -q 'gameHome'
! printf '%s' "$page" | grep -Eq 'fileBase|loadFromHome'
printf '%s' "$page" | grep -Fq "new URL('./runtime-fixture-index.js', runtimeOrigin || document.baseURI)"
printf '%s' "$page" | grep -Fq 'class="game-mode"'
! printf '%s' "$page" | grep -Fq 'id="landing"'

python3 - "$source/build.json" <<'PYTHON'
import sys,json
from pathlib import Path
p=Path(sys.argv[1]);r=json.loads(p.read_text());r['revision']='0'*40;p.write_text(json.dumps(r))
PYTHON
if python3 scripts/package_crazygames.py --source "$source" --output "$output" >"$work/stale.log" 2>&1; then
  echo 'The stale web build was accepted' >&2
  exit 1
fi
grep -q 'The web build receipt names another revision' "$work/stale.log"

echo 'CrazyGames package fixture and provenance checks passed'
