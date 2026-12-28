-- Run from an empty directory containing only the extracted campaign.
local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local campaign = fixture.campaign()
local game = {}
local function play(number)
  assert(engine.ShoveyLoad(campaign, game, number), "cannot load level " .. number)
  local route = levels.ShoveyLevelSolution(campaign, number)
  for index = 1, #route do
    replay.action(game, string.sub(route, index, index))
  end
  assert(game.won and not game.lost, "packaged route failed for level " .. number)
end
for number = 1, campaign.count do play(number) end
play(levels.CHEST_LEVEL)
print("Loaded and won " .. campaign.count .. " packaged levels and 29a offline")
