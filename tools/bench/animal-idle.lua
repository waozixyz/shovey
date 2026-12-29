-- Compare the same frozen interval before any animal is due. Force only
-- the scan on the reference path, keeping scheduled times and RNG intact.
local effects = require("../../game/play/board_effects")
local rules = require("../../game/puzzle/rules")
local engine = require("../../game/puzzle/engine")
local campaign = require("../../tests/test_support").campaign()
local game = {}
for level = 1, campaign.count do
  assert(engine.ShoveyLoad(campaign, game, level))
  if not game.noAnimals then break end
end
local state = assert(effects.wander(nil, game, 0))
local deadline = state.nextAnimal
assert(deadline >= 0.2 and deadline < 1.6)
local original, calls = rules.ShoveyAnimal, 0
rules.ShoveyAnimal = function(kind) calls = calls + 1; return original(kind) end
local function frames(scan)
  for frame = 1, 60 do
    if scan then state.nextAnimal = nil end
    local same, moved, steps = effects.wander(state, game, deadline * frame / 61)
    assert(same == state and state.nextAnimal == deadline and not moved and not steps)
  end
end
frames(true)
assert(calls == 60 * rules.SHOVEY_CELLS)
calls = 0
frames(false)
assert(calls == 0)
rules.ShoveyAnimal = original
print("Level, first deadline", game.level, deadline)
local function sample(scan)
  local start = os.clock()
  frames(scan)
  return (os.clock() - start) * 1000
end
for pair = 1, 5 do
  local scan, idle
  if pair % 2 == 1 then scan = sample(true); idle = sample(false)
  else idle = sample(false); scan = sample(true) end
  print("60 updates CPU ms scan / idle", scan, idle)
end
os.exit(0)
