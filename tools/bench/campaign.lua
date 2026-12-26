-- Isolate action CPU time. Print the same complete rows as verifyCampaign so
-- the Linux benchmark's reference digest checks each measured invocation.
local engine = require("../../game/puzzle/engine")
local levels = require("../../game/puzzle/levels")
local replay = require("../../game/puzzle/level_replay")
local campaign = require("../../tests/test_support").campaign()
local elapsed, actions = 0, 0
for index = 1, campaign.count + 1 do
  local number = index <= campaign.count and index or levels.CHEST_LEVEL
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, number))
  local solution = levels.ShoveyLevelSolution(campaign, number)
  local changed = 0
  local start = os.clock()
  for at = 1, #solution do
    if replay.action(game, string.sub(solution, at, at)) then changed = changed + 1 end
  end
  elapsed = elapsed + (os.clock() - start)
  actions = actions + #solution
  assert(game.won and not game.lost, "Failed board " .. number)
  print(string.format("level %d won=%s actions=%d changed=%d moves=%d state=%s", number,
    tostring(game.won), #solution, changed, game.moves, engine.ShoveySave(campaign, game)))
end
assert(campaign.count == 175 and actions == 25792)
print(string.format("actions_ms %.6f", elapsed * 1000))
