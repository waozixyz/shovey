local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local guide = require("./guide")
local replay = require("../puzzle/level_replay")
local solver = require("../solver/solver")
local hints = {}

local function track(kind)
  return kind >= 29 and kind <= 31
end

function hints.same(a, b, ambient, ignoreWalker, ignoreTrack)
  if (not ignoreWalker and a.player ~= b.player) or a.powers ~= b.powers or a.keys ~= b.keys or
    a.lost ~= b.lost or a.won ~= b.won then
    return false
  end
  if not ignoreWalker and bit.band(a.powers, rules.SHOVEY_AMMO) ~= 0 and a.direction ~= b.direction then
    return false
  end
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local left, right = a.ground[at], b.ground[at]
    if ambient and left ~= right then
      if rules.ShoveyAnimal(left) then left = rules.ShoveyFish(left) and 64 or 0 end
      if rules.ShoveyAnimal(right) then right = rules.ShoveyFish(right) and 64 or 0 end
    end
    if a.objects[at] ~= b.objects[at] or a.tiles[at] ~= b.tiles[at] or
      (left ~= right and not (ignoreTrack and track(left) and track(right))) then
      return false
    end
    local ground = a.ground[at]
    if a.light_from[at] ~= b.light_from[at] and rules.ShoveyShooter(ground) then
      if rules.ShoveyShooterPhase(a, at) ~= rules.ShoveyShooterPhase(b, at) then
        return false
      end
    elseif a.light_from[at] ~= b.light_from[at] and ((ground == 29 and not ignoreTrack) or (not ambient and rules.ShoveyAnimal(ground))) then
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
      if cell < 0 then topic, cell = 18, guide.focus(board, 18); kind = board.ground[cell] end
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

local function walker(board, armed)
  return board.player * 4 + (armed and board.direction or 0)
end

-- The lookup runs in short turns. Each search calls done with its result, and
-- a turn returns the function that goes on in the next one, or nil at the end.

-- A detour can rejoin at any reachable point on the route. The closest point
-- by straight-line distance may be on the far side of a one-way passage.
local function walkToRoute(target, joins, armed, done)
  local root = walker(target, armed)
  local queue, parent, letters = { root }, { [root] = root }, {}
  local head = 1
  local function turn()
    while head <= #queue do
      local current = queue[head]
      local at = joins[current]
      if at then
        local backwards = {}
        while current ~= root do
          backwards[#backwards + 1], current = letters[current], parent[current]
        end
        return done(at, string.reverse(table.concat(backwards)))
      end
      for side = 0, 3 do
        local board = rules.ShoveyCopy(target)
        board.player, board.direction = math.floor(current / 4), current % 4
        rules.ShoveyMove(board, side)
        local nextPosition = walker(board, armed)
        if not parent[nextPosition] and hints.same(board, target, true, true) then
          parent[nextPosition], letters[nextPosition] = current, tostring(side)
          queue[#queue + 1] = nextPosition
        end
      end
      head = head + 1
      if head % 8 == 1 then return turn end
    end
    return done()
  end
  return turn()
end

local function animalInWay(board)
  local to = rules.ShoveyNeighbor(board.player, board.direction)
  if to >= 0 and board.objects[to] ~= 0 then to = rules.ShoveyNeighbor(to, board.direction) end
  return to >= 0 and rules.ShoveyAnimal(board.ground[to])
end

-- The player can wait while reading the board. A wagon that has already
-- advanced needs fewer waits, and an animal may now block a walk or push.
-- Only return the edited route if it wins from the actual position.
local function verify(hint, route, done)
  hint.verifying = true
  local board, steps, first = rules.ShoveyCopy(hint.target), {}, 1
  local function turn()
    local last = math.min(first + 95, #route)
    for index = first, last do
      local letter = string.sub(route, index, index)
      local moved = replay.action(board, letter)
      if not moved and tonumber(letter) and animalInWay(board) then
        for _ = 1, 12 do
          if not rules.ShoveyTick(board) then break end
          steps[#steps + 1] = "t"
          if replay.action(board, letter) then break end
        end
      end
      steps[#steps + 1] = letter
      if board.lost then return done() end
      if board.won then return done(table.concat(steps)) end
    end
    first = last + 1
    if first > #route then return done() end
    return turn
  end
  return turn()
end

-- Track paint is permanent. A wagon can pass its planned stopping point
-- and come back on painted track, so match its position and heading, then
-- verify the entire adjustment (including intersections and pushed crates).
local function wagonPositions(board)
  local positions = {}
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if board.ground[at] == 29 then
      positions[#positions + 1] = string.char(at, board.light_from[at])
    end
  end
  return table.concat(positions)
end

local function retime(hint, clock, route, done)
  local _, waits = string.gsub(route, "t", "")
  local phases, tick, last = {}, 0, math.min(waits, rules.SHOVEY_CELLS)
  local board = rules.ShoveyCopy(hint.target)
  local tried, attempts = {}, 0
  local attempt
  local function advance()
    if not rules.ShoveyBlocksTick(board) then return done() end
    tick = tick + 1
    if tick % 16 == 0 then return attempt end
    return attempt()
  end
  attempt = function()
    if tick > rules.SHOVEY_CELLS then return done() end
    local phase = phases[wagonPositions(board)]
    if not phase or tried[phase - tick] then return advance() end
    local skip = phase - tick
    local adjusted = skip > 0 and string.gsub(route, "t", "", skip) or string.rep("t", -skip) .. route
    return verify(hint, adjusted, function(candidate)
      if candidate then return done(candidate) end
      tried[skip], attempts = true, attempts + 1
      if attempts == 4 then return done() end
      return advance
    end)
  end
  local function collect()
    while tick <= last do
      local key = wagonPositions(clock)
      if key == "" or phases[key] then break end
      phases[key] = tick
      if not rules.ShoveyBlocksTick(clock) then break end
      tick = tick + 1
      if tick % 16 == 0 and tick <= last then return collect end
    end
    tick = 0
    return attempt()
  end
  return collect()
end

local function lookup(hint)
  local target, route = hint.target, hint.route
  local board = rules.ShoveyCopy(hint.initial)
  local armed = bit.band(target.powers, rules.SHOVEY_AMMO) ~= 0
  local joins, first, exact, timed, clock = {}, 1
  local function finish(candidate)
    if not candidate then return end
    hint.route, hint.match = candidate, 1
    actions(hint, candidate, target)
  end
  local function wait(candidate)
    if candidate or not timed then return finish(candidate) end
    return retime(hint, clock, string.sub(route, timed), finish)
  end
  local function compare()
    if not board.won or board.lost then hint.route = ""; return end
    if target.lost then
      hint.restart = true
      actions(hint, route, hint.initial)
    elseif exact then
      -- The scan already replayed this exact state through to victory.
      hint.match = exact
      actions(hint, string.sub(route, exact), target)
    elseif next(joins) then
      return walkToRoute(target, joins, armed, function(at, prefix)
        if not at then return wait() end
        return verify(hint, prefix .. string.sub(route, at), wait)
      end)
    else
      return wait()
    end
  end
  local function scan()
    local last = math.min(first + 95, #route)
    for index = first, last do
      if not target.lost then
        if hints.same(target, board) then
          exact = index
        elseif not exact and hints.same(target, board, true, true) then
          joins[walker(board, armed)] = index
        elseif not exact and not timed and hints.same(target, board, true, false, true) then
          timed, clock = index, rules.ShoveyCopy(board)
        end
      end
      replay.action(board, string.sub(route, index, index))
      if board.lost or board.won then
        route = string.sub(route, 1, index)
        hint.route = route
        return compare()
      end
    end
    first = last + 1
    if first > #route then return compare() end
    return scan
  end
  return scan
end

local function search(hint)
  if hint.target.lost then
    hint.restart = true
    mechanics(hint)
  else
    hint.search = solver.start(hint.target, 2000)
    -- Interactive advice has a much smaller latency budget than proving an
    -- editor draft. Count walker visits, including walks within one region.
    hint.search.visitLimit = 384
  end
end

function hints.start(campaign, board)
  local route = campaign.solutions[board.level] or ""
  local hint = { target = rules.ShoveyCopy(board), initial = {}, route = route, status = "thinking" }
  if board.won then
    hint.status = "unavailable"
  elseif type(route) == "string" and route ~= "" and not string.find(route, "[^0-3ft]") and
    engine.ShoveyLoad(campaign, hint.initial, board.level) then
    hint.lookup = lookup(hint)
  else
    hint.route = ""
    search(hint)
  end
  return hint
end

function hints.step(hint)
  if hint.status ~= "thinking" then return end
  if hint.lookup then
    hint.lookup = hint.lookup()
    if hint.lookup then return end
    if hint.status == "thinking" then search(hint) end
    return
  end
  local work = hint.search
  solver.step(work, 8)
  if work.status == "running" then return end
  hint.search = nil
  if work.status == "won" then
    hint.route, hint.match = work.route, 1
    actions(hint, work.route, hint.target)
  else
    hint.restart = work.status == "never"
    if hint.restart and hint.route ~= "" then
      actions(hint, hint.route, hint.initial)
    else
      mechanics(hint)
    end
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
