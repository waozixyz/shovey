local rules = require("./rules")
local engine = require("./engine")
local levels = require("./levels")
local replay = {}

function replay.action(game, action)
  if action == "f" then
    return rules.ShoveyFire(game)
  elseif action == "t" then
    return rules.ShoveyTick(game)
  end
  local direction = tonumber(action)
  if not direction or direction < 0 or direction > 3 then
    error("invalid Classic action " .. action)
  end
  return rules.ShoveyMove(game, direction)
end

-- With OWN a slide starts on GAME itself, as every other move does. SLIDE is for
-- a caller that adds the later boards of a slide itself.
function replay.frames(game, direction, own, slide)
  local frames = {}
  -- Without slide power only the first landing can start a slide. A portal
  -- always exits on another portal, so distant ice cannot affect this move.
  if direction >= 0 then
    local heading = direction
    if bit.band(game.powers, rules.SHOVEY_REVERSE) ~= 0 then heading = (heading + 2) % 4 end
    local to = rules.ShoveyNeighbor(game.player, heading)
    if bit.band(game.powers, rules.SHOVEY_SLIDE) ~= 0 or game.ground[to] == rules.SHOVEY_ICE then
      if rules.ShoveyMoveFrames(game, direction, frames, nil, own, slide) > 0 then
        return frames, true
      end
    end
  end
  local step = direction >= 0 and rules.ShoveyMove or rules.ShoveyFire
  local changed = step(game, direction)
  frames[1] = game
  return frames, changed
end

local function traceCell(trace, offset, cell)
  return cell >= 0 and cell < rules.SHOVEY_CELLS and rules.ShoveyByte(trace, offset) == cell
end

function replay.ShoveyRulesVerify(level, map, actions, trace, moves)
  if level < 1 or level > 4096 or #actions < 1 or #actions > 60000 or
    #trace < 2 or #trace > 240000 or #trace % 2 ~= 0 or moves < 1 then
    return false
  end
  local game = {}
  if not rules.ShoveyLoadData(game, level, map) or not traceCell(trace, 0, game.player) then
    return false
  end
  local offset = 2
  for index = 1, #actions do
    local action = string.sub(actions, index, index)
    local previous = rules.ShoveyCopy(game)
    local frames
    if action >= "0" and action <= "3" then
      frames = replay.frames(game, tonumber(action))
    elseif action == "f" or action == "t" then
      replay.action(game, action)
      frames = { game }
    else
      return false
    end
    for _, nextFrame in ipairs(frames) do
      local entrance = rules.ShoveyNeighbor(previous.player, nextFrame.direction)
      if nextFrame.teleports > previous.teleports and entrance >= 0 and
        (previous.ground[entrance] == 8 or rules.ShoveyColorPortal(previous.ground[entrance])) then
        if not traceCell(trace, offset, entrance) or not traceCell(trace, offset + 2, nextFrame.player) then
          return false
        end
        offset = offset + 4
      elseif previous.player ~= nextFrame.player then
        if not traceCell(trace, offset, nextFrame.player) then
          return false
        end
        offset = offset + 2
      end
      previous = nextFrame
    end
    game = frames[#frames]
  end
  return offset == #trace and game.moves == moves and game.won and not game.lost
end

-- Campaign authors can replay the exact campaign loaded by the player with
-- SHOVEY_VERIFY_ROUTES=1, without changing the player's progress.
function replay.verifyCampaign(campaign)
  local count, won = campaign.count, 0
  for index = 1, count + 1 do
    local number = index <= count and index or levels.CHEST_LEVEL
    local game = {}
    assert(engine.ShoveyLoad(campaign, game, number), "cannot load level " .. number)
    local solution = levels.ShoveyLevelSolution(campaign, number)
    local changed = 0
    for at = 1, #solution do
      if replay.action(game, string.sub(solution, at, at)) then changed = changed + 1 end
    end
    if game.won and not game.lost then won = won + 1 end
    print(string.format("level %d won=%s actions=%d changed=%d moves=%d state=%s", number,
      tostring(game.won), #solution, changed, game.moves or -1, engine.ShoveySave(campaign, game)))
  end
  print(string.format("replayed %d levels: %d won, %d failed", count + 1, won, count + 1 - won))
  assert(won == count + 1, "campaign has a failing stored solution")
end

return replay
