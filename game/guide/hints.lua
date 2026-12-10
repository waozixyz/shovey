local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local guide = require("./guide")
local replay = require("../puzzle/level_replay")
local solver = require("../solver/solver")
local hints = {}

function hints.same(a, b, ambient, ignoreWalker)
  if (not ignoreWalker and a.player ~= b.player) or a.powers ~= b.powers or a.keys ~= b.keys or
    a.lost ~= b.lost or a.won ~= b.won then
    return false
  end
  if not ignoreWalker and bit.band(a.powers, rules.SHOVEY_AMMO) ~= 0 and a.direction ~= b.direction then
    return false
  end
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local left, right = a.ground[at], b.ground[at]
    if ambient then
      if rules.ShoveyAnimal(left) then left = rules.ShoveyFish(left) and 64 or 0 end
      if rules.ShoveyAnimal(right) then right = rules.ShoveyFish(right) and 64 or 0 end
    end
    if left ~= right or a.objects[at] ~= b.objects[at] then
      return false
    end
    local ground = a.ground[at]
    if rules.ShoveyShooter(ground) then
      if rules.ShoveyShooterPhase(a, at) ~= rules.ShoveyShooterPhase(b, at) then
        return false
      end
    elseif (ground == 29 or (not ambient and rules.ShoveyAnimal(ground))) and a.light_from[at] ~= b.light_from[at] then
      return false
    end
  end
  return true
end

local function actions(hint, route, game)
  if route == "" then
    hint.status = "unavailable"
    return
  end
  hint.preview = string.sub(route, 1, 12)
  hint.status = "ready"
  local board = rules.ShoveyCopy(game)
  for index = 1, math.min(128, #route) do
    local action = string.sub(route, index, index)
    local topic, kind, cell
    if action == "f" then
      topic, kind, cell = 11, 26, board.player
    elseif action == "t" then
      topic, kind, cell = 13, 29, guide.focus(board, 13)
    else
      local side = tonumber(action)
      if bit.band(board.powers, rules.SHOVEY_REVERSE) ~= 0 then
        side = (side + 2) % 4
      end
      cell = rules.ShoveyNeighbor(board.player, side)
      if cell >= 0 then
        kind = board.objects[cell] ~= 0 and board.objects[cell] or board.ground[cell]
        topic = guide.kind(kind)
        if rules.ShoveyHome(kind) and rules.ShoveyRemaining(board) == 0 then topic = 0 end
        if topic == 18 then topic = nil end
      end
    end
    if topic and cell >= 0 then
      hint.focus, hint.kind, hint.topic = cell, kind, topic
      return
    end
    replay.action(board, action)
  end
  hint.focus, hint.kind, hint.topic = guide.focus(board, 0), 7, 0
end

local function mechanics(hint)
  local board = hint.target
  local topic, nearest = 0, math.huge
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local ground, object = board.ground[at], board.objects[at]
    local candidate
    if rules.ShoveyBallColor(object) > 0 then candidate = 1
    elseif ground == 18 and not rules.ShoveyCrate(object) then candidate = 2
    elseif ground == 21 or ground == 56 then candidate = 3
    elseif object == 19 then candidate = 4
    elseif rules.ShoveyColorGoal(ground) and not rules.ShoveyGoalDone(ground, object) then candidate = 16
    elseif ground == rules.SHOVEY_LASER_RECEIVER and not rules.ShoveyLaserLit(board, at) then candidate = 30
    elseif object == 40 then candidate = 17
    elseif ground == 29 or ground == 30 then candidate = 13
    elseif object == 28 then candidate = 11 end
    local distance = guide.steps(board.player, at)
    if candidate and distance < nearest then
      topic, nearest = candidate, distance
      hint.focus, hint.kind = at, object ~= 0 and object or ground
    end
  end
  hint.topic = topic
  hint.topics = { topic }
  if hint.restart then
    hint.topics = { 27, topic }
  elseif topic ~= 0 then
    hint.topics[2] = 0
  end
  hint.status = "ready"
end

local function verify(hint, at)
  hint.at, hint.match = at, at
  hint.replay = rules.ShoveyCopy(hint.target)
  hint.verifying = true
end

local function walker(board, armed)
  return board.player * 4 + (armed and board.direction or 0)
end

local function finishSearch(hint, never)
  hint.restart = hint.target.lost or never
  if hint.restart and hint.route ~= "" then
    actions(hint, hint.route, hint.initial)
  else
    mechanics(hint)
  end
end

local function search(hint)
  if hint.target.lost then
    finishSearch(hint, true)
  else
    hint.search = solver.start(hint.target, 2000)
    hint.status = "thinking"
  end
end

local function tryJoin(hint)
  local armed = bit.band(hint.target.powers, rules.SHOVEY_AMMO) ~= 0
  local root = walker(hint.target, armed)
  local queue, parent, letters = { root }, { [root] = root }, {}
  local head = 1
  while head <= #queue do
    local current = queue[head]
    if current == hint.joinWalker then
      local backwards = {}
      while current ~= root do
        backwards[#backwards + 1], current = letters[current], parent[current]
      end
      local route = string.reverse(table.concat(backwards)) .. string.sub(hint.route, hint.joinAt)
      if #route >= 32768 then return false end
      hint.route, hint.joinAt, hint.exact = route, nil, nil
      verify(hint, 1)
      return true
    end
    for side = 0, 3 do
      local board = rules.ShoveyCopy(hint.target)
      board.player, board.direction = math.floor(current / 4), current % 4
      rules.ShoveyMove(board, side)
      local nextPosition = walker(board, armed)
      if not parent[nextPosition] and not board.lost and hints.same(board, hint.target, true, true) then
        parent[nextPosition], letters[nextPosition] = current, tostring(side)
        queue[#queue + 1] = nextPosition
      end
    end
    head = head + 1
    if (head - 1) % 8 == 0 then coroutine.yield() end
  end
  return false
end

function hints.start(campaign, board)
  local hint = { target = rules.ShoveyCopy(board), initial = {}, route = campaign.solutions[board.level] or "", at = 1 }
  if board.won then
    hint.status = "unavailable"
  elseif hint.route ~= "" and engine.ShoveyLoad(campaign, hint.initial, board.level) then
    hint.replay = rules.ShoveyCopy(hint.initial)
    hint.status = "thinking"
  else
    hint.route = ""
    search(hint)
  end
  return hint
end

local function join(hint)
  if hint.joinAt and not hint.target.lost then
    hint.join = coroutine.create(function() return tryJoin(hint) end)
  else
    search(hint)
  end
end

function hints.step(hint)
  if hint.status ~= "thinking" then
    return
  end
  if hint.search then
    solver.step(hint.search, 8)
    local status = hint.search.status
    if status == "running" then return end
    if status == "won" then
      actions(hint, hint.search.route, hint.target)
    else
      finishSearch(hint, status == "never")
    end
    hint.search = nil
    return
  end
  if hint.join then
    local ok, matched = coroutine.resume(hint.join)
    assert(ok, matched)
    if coroutine.status(hint.join) == "dead" then
      hint.join = nil
      if not matched then search(hint) end
    end
    return
  end
  for _ = 1, 32 do
    if hint.at > #hint.route then
      if hint.verifying then
        if hint.replay.won then
          actions(hint, string.sub(hint.route, hint.match), hint.target)
        else
          join(hint)
        end
      elseif not hint.replay.won then
        hint.route, hint.joinAt = "", nil
        search(hint)
      elseif hint.exact or hint.match then
        verify(hint, hint.exact or hint.match)
      else
        join(hint)
      end
      return
    end
    if not hint.verifying then
      if hints.same(hint.target, hint.replay) then
        hint.exact = hint.at
      elseif hints.same(hint.target, hint.replay, true) then
        hint.match = hint.at
      elseif hints.same(hint.target, hint.replay, true, true) then
        local distance = guide.steps(hint.target.player, hint.replay.player)
        if distance < (hint.joinDistance or math.huge) then
          hint.joinDistance, hint.joinAt = distance, hint.at
          hint.joinWalker = walker(hint.replay, bit.band(hint.replay.powers, rules.SHOVEY_AMMO) ~= 0)
        end
      end
    end
    replay.action(hint.replay, string.sub(hint.route, hint.at, hint.at))
    hint.at = hint.at + 1
  end
end

function hints.floor(campaign, level)
  if level % 7 ~= 0 or level < 1 or level > math.min(campaign.count, 175) then
    return
  end
  local board = {}
  if not engine.ShoveyLoad(campaign, board, level) then
    return
  end
  local start, route = board.player, campaign.solutions[level] or ""
  for index = 1, math.min(#route, 21) do
    replay.action(board, string.sub(route, index, index))
    if board.player ~= start and not board.won and not board.lost and board.objects[board.player] == 0 then
      return board.player
    end
  end
end

return hints
