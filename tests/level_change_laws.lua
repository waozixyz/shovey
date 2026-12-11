local change = require("../game/play/level_change")

for ms = 0, 400 do assert(change.shade(ms, -1) == 0) end
for ms = 0, 749 do
  assert(not change.continues(ms))
  local delta = change.shade(ms + 1, -1) - change.shade(ms, -1)
  assert(delta >= 0 and delta <= 10)
end
for ms = 750, 5000 do assert(change.continues(ms)) end
assert(change.shade(750, -1) == 1000 and change.shade(-1, 0) == 1000)
for ms = 0, 400 do
  local delta = change.shade(-1, ms) - change.shade(-1, ms + 1)
  assert(delta >= 0 and delta <= 10)
end
for ms = 350, 5000 do assert(change.shade(-1, ms) == 0) end
for win = -1, 1000 do
  for entered = -1, 500 do
    local value = change.shade(win, entered)
    assert(value >= 0 and value <= 1000)
  end
end
assert(change.shade(-1, -1) == 0)
print("Level change laws: exhaustive hold, shade, fade and time domains passed")
