-- Compare the direct renderer with and without the slide's sparse layer lists.
local board = require("../../game/play/shovey_board")
local atlas = require("../../game/ui/sprite_atlas")
local engine = require("../../game/puzzle/engine")
local campaign = require("../../tests/test_support").campaign()
local sheet, game, log = {}, {}
local function record(...)
  if log then log[#log + 1] = table.concat({...}, ",") end
end
love = { graphics = { setColor = record, rectangle = record, circle = record } }
atlas.draw = function(_, name, wide, x, y, w, h) record(name, tostring(wide), x, y, w, h) end
local function run(wide, indexed, verify, sliding)
  local grid = board.layout(5, 7, 320, 320, wide, true)
  grid.crossing = indexed
  -- Keep all columns visible to compare the exact same draw stream.
  if sliding == "stepped" then
    grid.width, grid.height, grid.slideOffset = 330, 334, 0
  end
  local layers = board.layers(game, 0.4, wide)
  log = verify and {} or nil
  local start = os.clock()
  for i = 0, 32 do
    local now = 0.4 + i / 60
    board.animate(layers, game, now, wide)
    board.draw(sheet, game, grid, layers, 0, true, now, nil, nil, nil, not sliding)
  end
  local elapsed = (os.clock() - start) * 1000
  if verify then return table.concat(log, "|") end
  return elapsed
end
for _, level in ipairs({1, 29}) do
  assert(engine.ShoveyLoad(campaign, game, level))
  for _, wide in ipairs({false, true}) do
    assert(run(wide, false, true) == run(wide, true, true))
    local floor, calls = math.floor, 0
    math.floor = function(n) calls = calls + 1; return floor(n) end
    local direct = run(wide, true, true, "sparse")
    local before = calls
    calls = 0
    local stepped = run(wide, true, true, "stepped")
    math.floor = floor
    assert(direct == stepped, "crossing floor changed sprite order or position")
    print("Level, landscape, sparse and stepped math.floor calls", level, wide, before, calls)
    assert(calls < before - 33 * 120)
  end
end
print("Matched 264 frames of ordered sprite and graphic calls")
for pair = 1, 5 do
  local full, sparse
  if pair % 2 == 1 then full = run(false, false); sparse = run(false, true)
  else sparse = run(false, true); full = run(false, false) end
  print("Level 29 CPU ms per 33 frames full / sparse", full, sparse)
end
for pair = 1, 5 do
  local sparse, stepped
  if pair % 2 == 1 then sparse = run(false, true, false, "sparse"); stepped = run(false, true, false, "stepped")
  else stepped = run(false, true, false, "stepped"); sparse = run(false, true, false, "sparse") end
  print("Level 29 CPU ms per 33 frames sparse / stepped", sparse, stepped)
end
os.exit(0)
