local rules = require("./rules")
local replay = {}

function replay.action(game, action)
  if action == "f" then
    return rules.ShoveyFire(game)
  elseif action == "t" then
    return rules.ShoveyTick(game)
  end
  local direction = tonumber(action)
  assert(direction and direction >= 0 and direction <= 3, "invalid Classic action " .. action)
  return rules.ShoveyMove(game, direction)
end

function replay.frames(game, direction)
  local frames = {}
  if direction >= 0 and (bit.band(game.powers, rules.SHOVEY_SLIDE) ~= 0 or
    game.ground[game.player] == rules.SHOVEY_ICE or rules.ShoveyHasIce(game)) then
    if rules.ShoveyMoveFrames(game, direction, frames) > 0 then
      return frames, true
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

return replay
