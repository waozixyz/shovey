-- Check the animated player against the direct solution replay, including
-- intermediate stops on ice, failed pushes, ticks and shots.
local campaign = require("./test_support").campaign()
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local rules = require("../game/puzzle/rules")
local actions, slides = 0, 0
for index = 1, campaign.count + 1 do
  local number = index <= campaign.count and index or levels.CHEST_LEVEL
  local direct = {}
  assert(engine.ShoveyLoad(campaign, direct, number))
  local animated = rules.ShoveyCopy(direct)
  local solution = levels.ShoveyLevelSolution(campaign, number)
  for at = 1, #solution do
    local action = string.sub(solution, at, at)
    local changed = replay.action(direct, action)
    if action == "t" then
      assert(rules.ShoveyTick(animated) == changed)
    else
      local frames, moved = replay.frames(animated, action == "f" and -1 or tonumber(action))
      assert(moved == changed)
      if #frames > 1 then slides = slides + 1 end
      animated = frames[#frames]
    end
    if animated.player ~= direct.player or animated.moves ~= direct.moves or
        animated.direction ~= direct.direction or animated.won ~= direct.won or
        animated.lost ~= direct.lost or not rules.ShoveySameCells(animated, direct) then
      error("Animation differs at level " .. number .. " action " .. at)
    end
    actions = actions + 1
  end
  assert(animated.won and not animated.lost)
  assert(engine.ShoveySave(campaign, animated) == engine.ShoveySave(campaign, direct))
end
print("Animated campaign matched", campaign.count + 1, actions, slides)
