#!/bin/sh
# Fake shop answers only: no account, network, display or Dew spending.
set -eu
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS SESSION_MANAGER GDK_DISPLAY
export YUE_DESKTOP_RECOVERY=0
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
python3 - <<'PYTEST'
from pathlib import Path
import re
source = Path('game/profile/island_unlock.lua').read_text()
keys = set(re.findall(r'shovey_(?:island|shop)_[a-z]+(?:_[a-z]+)*', source))
locales = list(Path('src/locales').glob('*.txt'))
assert len(locales) == 12 and len(keys) >= 9
for locale in locales:
    text = locale.read_text()
    for key in keys:
        assert text.count(f'[{key}]') == 1, (locale, key)
        assert re.search(r'\[' + key + r'\]\n[^\n]+\n---', text), (locale, key)
print(f'Island copy: {len(keys)} keys in 12 locales')
PYTEST
exec sh tests/run_lua_test.sh island_unlock_test
