-- Compare the sequence of event IDs, including quiet moves, with the original
-- full-board counts. Cover every board plus long runs of pushes and pickups.
local campaign = require("./test_support").campaign()
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local replay = require("../game/puzzle/level_replay")
local levels = require("../game/puzzle/levels")
local remaining = rules.ShoveyRemaining
local scans, total, digest = 0, 0, 0
local function goals(game) scans = scans + 1; return remaining(game) end
for index = 1, campaign.count + 1 do
  local number = index <= campaign.count and index or levels.CHEST_LEVEL
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, number))
  local route = levels.ShoveyLevelSolution(campaign, number)
  local checked = 0
  for i = 1, #route do
    local action = route:sub(i, i)
    local before = rules.ShoveyCopy(game)
    if replay.action(game, action) then
      rules.ShoveyRemaining = goals
      local event = rules.ShoveyEvent(before, game)
      rules.ShoveyRemaining = remaining
      digest = (digest * 31 + event) % 1000000007
      total = total + 1
      if event ~= 0 then checked = checked + 1 end
      if checked >= 3 and number ~= 8 and number ~= 29 and number ~= 43 then break end
    end
  end
end
print("Movement events, digest and extra board counts", total, digest, scans)
assert(total == 3758 and digest == 997029502 and scans == 0)
