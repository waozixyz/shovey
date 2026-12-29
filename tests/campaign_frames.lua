-- Check the animated player against the direct solution replay, including
-- intermediate stops on ice, failed pushes, ticks and shots.
local campaign = require("./test_support").campaign()
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local rules = require("../game/puzzle/rules")
local play = require("../game/play/shovey_view")
local view = { campaign = campaign, page = "play", mini = true, muted = true }
local actions, slides, walks, finishes = 0, 0, 0, 0
local save = play.save
play.save = function(v)
  assert(v.game.won and v.checkpointPending and not v.slide)
  finishes = finishes + 1
end
for index = 1, campaign.count + 1 do
  local number = index <= campaign.count and index or levels.CHEST_LEVEL
  local direct = {}
  assert(engine.ShoveyLoad(campaign, direct, number))
  local animated = rules.ShoveyCopy(direct)
  local solution = levels.ShoveyLevelSolution(campaign, number)
  for at = 1, #solution do
    local action = string.sub(solution, at, at)
    local walk, _, finish = rules.ShoveyPlainWalk(animated, tonumber(action) or -1)
    local changed = replay.action(direct, action)
    if walk or finish then
      assert(changed and rules.ShoveySameCells(animated, direct))
      assert(direct.moves == animated.moves + 1 and direct.player ~= animated.player)
      assert(direct.teleports == animated.teleports and direct.powers == animated.powers and
        direct.keys == animated.keys and direct.won == (finish == true) and not direct.lost)
      -- Exercise the player shortcut alongside the two reference replays.
      view.game = rules.ShoveyCopy(animated)
      view.saveDue, view.checkpointPending = false, false
      local previous = finishes
      play.act(view, tonumber(action))
      if finish then
        assert(finishes == previous + 1 and view.game.won)
        assert(engine.ShoveySave(campaign, view.game) == engine.ShoveySave(campaign, direct))
      else
        assert(view.saveDue and view.checkpointPending and not view.slide and not view.edge)
        walks = walks + 1
      end
      assert(view.game.player == direct.player and view.game.direction == direct.direction and
        view.game.moves == direct.moves and rules.ShoveySameCells(view.game, direct))
    end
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
play.save = save
assert(walks > 0 and finishes > 0)
print("Direct exit walks", finishes)
print("Animated campaign matched", campaign.count + 1, actions, slides, "plain walks", walks)
