-- Isolate the shooter overlay. Compare identical loaded boards with and
-- without the fixed actor index. CPU samples exclude setup and validation.
local effects = require("../../game/play/board_effects")
local board = require("../../game/play/shovey_board")
local rules = require("../../game/puzzle/rules")
local engine = require("../../game/puzzle/engine")
local campaign = require("../../tests/test_support").campaign()
local game, log = {}, {}
local function record(...) log[#log + 1] = table.concat({...}, ",") end
love = { graphics = { setColor = record, circle = record } }
local grid = board.layout(0, 0, 360, 600, false, true)
local function draw() effects.draw({}, grid, nil, game, 1.25) end
local function indexed(value)
  game.shooters, game.noShooters = value, value == ""
end
local checked = 0
for level = 1, campaign.count do
  assert(engine.ShoveyLoad(campaign, game, level))
  local sources = game.shooters
  if sources and #sources > 0 then
    game.powers = 0
    for phase = 0, rules.SHOVEY_SHOOTER_INTERVAL - 1 do
      game.moves = phase
      indexed(nil)
      log = {}
      draw()
      local expected = table.concat(log, "|")
      indexed(sources)
      log = {}
      draw()
      assert(expected ~= "" and table.concat(log, "|") == expected)
      checked = checked + 1
    end
  end
end
assert(checked > 0 and engine.ShoveyLoad(campaign, game, 1) and game.shooters == "")
print("Matched overlay phases", checked)
local function sample(sources)
  indexed(sources)
  local start = os.clock()
  for i = 1, 1000 do draw() end
  return (os.clock() - start) * 1000
end
for pair = 1, 5 do
  local scan, cached
  if pair % 2 == 1 then scan = sample(nil); cached = sample("")
  else cached = sample(""); scan = sample(nil) end
  print("Level 1 CPU ms per 1000 draws, scan / indexed", scan, cached)
end
os.exit(0)
