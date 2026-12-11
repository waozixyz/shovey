local rules = require("../puzzle/rules")
local estimate = {}
local floorAllows = rules.ShoveyFloorAllows
local cellCount, width = rules.SHOVEY_CELLS, rules.SHOVEY_WIDTH
local far, goalCost = 1000, 32

-- Immutable piece classifications come from the production rules.
local kindDrop = {}
local kindSolidDecor = {}
local kindShooter = {}
local kindHome = {}
local kindPitColor = {}
local kindBallColor = {}
local kindColorGoal = {}
local kindColorBlock = {}
local kindClosedDoor = {}
local kindGateColor = {}
local kindMossColor = {}
local kindCrate = {}
local kindBallForColor = {}
local kindLever = {}
local kindPaintColor = {}
for kind = 0, 255 do
  kindDrop[kind] = rules.ShoveyDrop(kind)
  kindSolidDecor[kind] = rules.ShoveySolidDecor(kind)
  kindShooter[kind] = rules.ShoveyShooter(kind)
  kindHome[kind] = rules.ShoveyHome(kind)
  kindPitColor[kind] = rules.ShoveyPitColor(kind)
  kindBallColor[kind] = rules.ShoveyBallColor(kind)
  kindColorGoal[kind] = rules.ShoveyColorGoal(kind)
  kindColorBlock[kind] = rules.ShoveyColorBlock(kind)
  kindClosedDoor[kind] = rules.ShoveyClosedDoor(kind)
  kindGateColor[kind] = rules.ShoveyGateColor(kind)
  kindMossColor[kind] = rules.ShoveyMossColor(kind)
  kindCrate[kind] = rules.ShoveyCrate(kind)
  kindBallForColor[kind] = rules.ShoveyBallForColor(kind)
  kindLever[kind] = rules.ShoveyLever(kind)
  kindPaintColor[kind] = rules.ShoveyPaintColor(kind)
end


local function distance(first, second)
  return math.abs(first % width - second % width) +
    math.abs(math.floor(first / width) - math.floor(second / width))
end

local function nearest(from, cells)
  local best = far
  for _, to in ipairs(cells) do
    if to ~= from then best = math.min(best, distance(from, to)) end
  end
  return best < far and best or 0
end

local function lasting(ground, piece, shut, bridges)
  if ground == 64 and bridges then return false end
  if ground == 12 or ground == 23 or kindDrop[ground] or
    kindSolidDecor[ground] or kindShooter[ground] then return true end
  if ground == 14 then return shut end
  if piece == 10 then return false end
  if kindHome[ground] or ground == 8 or ground == 11 or ground == 27 then return true end
  local pit = kindPitColor[ground]
  if pit > 0 then return kindBallColor[piece] ~= pit end
  return kindColorGoal[ground] and not kindColorBlock[piece]
end

local function eventuallyAllows(game, at, piece)
  if at < 0 then return false end
  local kind = game.ground[at]
  return kindClosedDoor[kind] or kindGateColor[kind] >= 0 or kindMossColor[kind] >= 0 or
    kind == 21 or kind == 56 or kind == 25 or kind == 26 or kind == 33 or kind == 34 or kind == 35 or
    floorAllows(game, at, piece)
end

-- Pull backwards from the goals to count pushes. The dynamic field gives
-- other pieces a cost, while the static one only checks lasting walls.
local function pushField(game, piece, sources, starts, shut, bridges, spare)
  local costs, queued, queue = {}, {}, {}
  for index, at in ipairs(sources) do
    local start = starts and starts[index] or 0
    costs[at] = math.min(costs[at] or far, start)
    if not queued[at] then
      queue[#queue + 1] = at
      queued[at] = true
    end
  end
  local head = 1
  while head <= #queue do
    local at = queue[head]
    head = head + 1
    queued[at] = false
    for side = 0, 3 do
      local from = rules.ShoveyNeighbor(at, side)
      local behind = rules.ShoveyNeighbor(from, side)
      if behind >= 0 then
        local cost = costs[at] + 1
        local passable
        if starts then
          local allows = spare and eventuallyAllows or floorAllows
          passable = allows(game, from, piece) and allows(game, behind, 10)
          if game.objects[from] ~= 0 and game.objects[from] ~= piece then cost = cost + 3 end
          if game.objects[behind] ~= 0 then cost = cost + 3 end
        else
          passable = not lasting(game.ground[from], piece, shut, bridges) and
            not lasting(game.ground[behind], 10, shut, bridges)
        end
        if passable and cost < (costs[from] or far) then
          costs[from] = cost
          if not queued[from] then
            queue[#queue + 1] = from
            queued[from] = true
          end
        end
      end
    end
  end
  return costs
end

local function doorAreas(game, bridges)
  local areas = {}
  for start = 0, cellCount - 1 do
    if not areas[start] and not lasting(game.ground[start], 10, true, bridges) then
      local queue, head = { start }, 1
      areas[start] = start
      while head <= #queue do
        local at = queue[head]
        head = head + 1
        for side = 0, 3 do
          local to = rules.ShoveyNeighbor(at, side)
          if to >= 0 and not areas[to] and not lasting(game.ground[to], 10, true, bridges) then
            areas[to] = start
            queue[#queue + 1] = to
          end
        end
      end
    end
  end
  return areas
end

function estimate.prepare(root)
  local terrain = { plate = {}, ball = {} }
  local plates, switches, doors, crateCount, plateCount = {}, {}, false, 0, 0
  for at = 0, cellCount - 1 do
    local ground = root.ground[at]
    if ground == 18 then
      plateCount = plateCount + 1
      if #plates < 32 then plates[#plates + 1] = at end
    end
    if ground == 13 then switches[#switches + 1] = at end
    if ground == 14 then doors = true end
    if kindCrate[root.objects[at]] then crateCount = crateCount + 1 end
  end
  local bridges = crateCount > 0
  terrain.spare = crateCount > plateCount
  terrain.doors = doors and #switches > 0
  for _, at in ipairs(plates) do
    terrain.plate[at] = { open = pushField(root, 9, { at }, nil, false, bridges),
      shut = pushField(root, 9, { at }, nil, true, bridges) }
  end
  if terrain.doors then
    terrain.areas = doorAreas(root, bridges)
    terrain.switch = pushField(root, 9, switches, nil, true, bridges)
    for color = 1, 6 do
      local sources = {}
      for at = 0, cellCount - 1 do
        local ground = root.ground[at]
        if kindPitColor[ground] == color or kindPaintColor[ground] > 0 then
          sources[#sources + 1] = at
        end
      end
      terrain.ball[color] = pushField(root, kindBallForColor[color], sources, nil, false, bridges)
    end
  end
  return terrain
end

local function ballCost(game, terrain, balls, holes, painters, goals, shut, doorPieces)
  local total = 0
  for color = 1, 6 do
    if #balls[color] > 0 then
      local sources, starts = {}, {}
      for _, at in ipairs(holes[color]) do
        sources[#sources + 1] = at
        starts[#starts + 1] = 0
      end
      for _, at in ipairs(painters) do
        sources[#sources + 1] = at
        starts[#starts + 1] = 1 + nearest(at, holes[kindPaintColor[game.ground[at]]])
      end
      local field = pushField(game, kindBallForColor[color], sources, starts, nil, nil, terrain.spare)
      for _, at in ipairs(balls[color]) do
        local pushes = field[at]
        if not pushes and terrain.doors then
          pushes = terrain.ball[color][at]
          if shut then doorPieces[#doorPieces + 1] = at end
        end
        total = total + (goalCost + (pushes or 100)) * (terrain.spare and 8 or 1)
        goals[#goals + 1] = at
      end
    end
  end
  return total
end

local function plateCost(terrain, crates, plates, goals, shut, doorPieces)
  local total, usedPlate, usedCrate = 0, {}, {}
  for _ = 1, math.min(#plates, #crates) do
    local bestPlate, bestCrate, best = nil, nil, far + 1
    for _, plate in ipairs(plates) do
      if not usedPlate[plate] then
        local field = terrain.plate[plate]
        for _, crate in ipairs(crates) do
          if not usedCrate[crate] then
            local pushes = math.min(field.open[crate] or far, field.shut[crate] or far)
            if pushes < best then bestPlate, bestCrate, best = plate, crate, pushes end
          end
        end
      end
    end
    usedPlate[bestPlate], usedCrate[bestCrate] = true, true
    total = total + goalCost + (best < far and best or 100)
    if shut and best < far and not terrain.plate[bestPlate].shut[bestCrate] then
      doorPieces[#doorPieces + 1] = bestCrate
    end
  end
  for _, plate in ipairs(plates) do
    if not usedPlate[plate] then total = total + goalCost + nearest(plate, crates) end
    goals[#goals + 1] = plate
  end
  return total
end

local function doorCost(terrain, player, goals, homes, crates, balls, doorPieces)
  local area = terrain.areas[player]
  local needed = #doorPieces > 0
  for _, goal in ipairs(goals) do
    if terrain.areas[goal] ~= area then
      needed = true
      local best, closest = far, nil
      for _, at in ipairs(crates) do
        local steps = distance(goal, at)
        if steps < best then best, closest = steps, at end
      end
      for color = 1, 6 do
        for _, at in ipairs(balls[color]) do
          local steps = distance(goal, at)
          if steps < best then best, closest = steps, at end
        end
      end
      if closest then doorPieces[#doorPieces + 1] = closest end
    end
  end
  for _, home in ipairs(homes) do
    if terrain.areas[home] ~= area then
      needed = true
      for _, at in ipairs(crates) do doorPieces[#doorPieces + 1] = at end
      break
    end
  end
  if not needed then return 0 end
  local pushes = far
  for _, at in ipairs(doorPieces) do pushes = math.min(pushes, terrain.switch[at] or far) end
  return goalCost * 8 + (pushes < far and pushes or 100)
end

local function targetCost(game, targets, ammunition, goals)
  if #targets == 0 then return 0 end
  local rows, columns, stands = {}, {}, {}
  local rowCount, columnCount = 0, 0
  local armed = bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0
  for _, target in ipairs(targets) do
    local row, column = math.floor(target / width), target % width
    if not rows[row] then rows[row] = true; rowCount = rowCount + 1 end
    if not columns[column] then columns[column] = true; columnCount = columnCount + 1 end
    if armed then
      for side = 0, 3 do
        local at = rules.ShoveyNeighbor(target, side)
        while at >= 0 and not rules.ShoveyShotStops(game, at) do
          if not stands[at] and game.objects[at] == 0 and floorAllows(game, at, 10) then
            stands[at] = true
            ammunition[#ammunition + 1] = at
          end
          at = rules.ShoveyNeighbor(at, side)
        end
      end
    end
  end
  for _, at in ipairs(ammunition) do goals[#goals + 1] = at end
  return goalCost * math.min(rowCount, columnCount) + (#ammunition == 0 and far or 0)
end

local function walkField(game, blockage)
  local queue, head = { game.player }, 1
  local costs, queued = { [game.player] = 0 }, { [game.player] = true }
  local previous = {}
  while head <= #queue do
    local at = queue[head]
    head = head + 1
    queued[at] = false
    for side = 0, 3 do
      local to = rules.ShoveyNeighbor(at, side)
      if eventuallyAllows(game, to, 10) then
        local cost = costs[at] + 1
        if game.objects[to] ~= 0 and game.objects[to] ~= 40 then cost = cost + blockage end
        if not floorAllows(game, to, 10) then cost = cost + blockage end
        if cost < (costs[to] or far) then
          costs[to] = cost
          previous[to] = at
          if not queued[to] then
            queue[#queue + 1] = to
            queued[to] = true
          end
        end
      end
    end
  end
  return costs, previous
end

-- With spare crates, guide the search through rooms and charge for moving a
-- blocker along the way. This is a priority and never rules out an action.
local function walkNearest(game, goals)
  if #goals == 0 then return 0 end
  local costs = walkField(game, 4)
  local best = far
  for _, at in ipairs(goals) do best = math.min(best, costs[at] or far) end
  return best < far and best or 100
end

local function markWalk(focus, walkingCosts, previous, at)
  if not at or not walkingCosts[at] then return end
  for _ = 1, cellCount do
    focus[at] = true
    at = previous[at]
    if not at then return end
  end
end

local function markPushes(game, focus, walkingCosts, previous, piece, at, sources, starts)
  if #sources == 0 then return end
  local costs = pushField(game, piece, sources, starts, nil, nil, true)
  for _ = 1, cellCount do
    focus[at] = true
    for _, target in ipairs(sources) do if target == at then return end end
    local best, support, bestCost, access = nil, nil, far, far
    for direction = 0, 3 do
      local to = rules.ShoveyNeighbor(at, direction)
      local behind = rules.ShoveyNeighbor(at, (direction + 2) % 4)
      if (costs[to] or far) < (costs[at] or far) and eventuallyAllows(game, to, piece) and
        eventuallyAllows(game, behind, 10) then
        local pushes = costs[to] + 1
        if game.objects[at] ~= 0 and game.objects[at] ~= piece then pushes = pushes + 3 end
        if game.objects[behind] ~= 0 then pushes = pushes + 3 end
        local walk = walkingCosts[behind] or far
        if pushes < bestCost or (pushes == bestCost and walk < access) then
          best, support, bestCost, access = to, behind, pushes, walk
        end
      end
    end
    if not best then markWalk(focus, walkingCosts, previous, at); return end
    markWalk(focus, walkingCosts, previous, support)
    focus[support] = true
    at = best
  end
end

-- Crates in an objective's push route or the walk to reach it cost one
-- macro move. Rearranging other spare crates costs sixteen in the queue.
function estimate.focus(game, terrain)
  if not terrain.spare then return nil end
  local walkingCosts, previous = walkField(game, 8)
  local focus, targets, ammunition, crates, plates, switches = {}, {}, {}, {}, {}, {}
  local ringRests, painters, holes = {}, {}, {}
  for color = 1, 6 do holes[color] = {} end
  local remaining = rules.ShoveyRemaining(game)
  for at = 0, cellCount - 1 do
    local ground, object = game.ground[at], game.objects[at]
    if ground == 21 or ground == 56 or object == 19 or object == 40 or kindLever[ground] or
      (remaining == 0 and kindHome[ground]) then markWalk(focus, walkingCosts, previous, at) end
    if kindCrate[object] then crates[#crates + 1] = at end
    if ground == 18 and not kindCrate[object] then plates[#plates + 1] = at end
    if ground == 13 and object == 0 then switches[#switches + 1] = at end
    if object == 28 then targets[#targets + 1] = at end
    if ground == 26 and bit.band(game.powers, rules.SHOVEY_AMMO) == 0 then ammunition[#ammunition + 1] = at end
    if kindColorGoal[ground] then ringRests[#ringRests + 1] = at end
    if kindPaintColor[ground] > 0 then painters[#painters + 1] = at end
    local pit = kindPitColor[ground]
    if pit > 0 then holes[pit][#holes[pit] + 1] = at end
  end
  for at = 0, cellCount - 1 do
    local object = game.objects[at]
    local color = kindBallColor[object]
    if color > 0 then
      -- Match the original ordered search: a ball is itself in focus;
      -- clearing spare crates along its estimated route keeps the full cost.
      -- Its push distance already contributes to the objective score.
      focus[at] = true
    elseif kindColorBlock[object] then
      markPushes(game, focus, walkingCosts, previous, object, at, ringRests, {})
    end
  end
  if #targets > 0 then
    local stands = {}
    targetCost(game, targets, ammunition, stands)
    for _, at in ipairs(stands) do markWalk(focus, walkingCosts, previous, at) end
  end
  for _, destinations in ipairs({ plates, switches }) do
    if #destinations > 0 then
      local costs = pushField(game, 9, destinations, {}, nil, nil, true)
      local best, pushes = nil, far
      for _, at in ipairs(crates) do
        if (costs[at] or far) < pushes then best, pushes = at, costs[at] end
      end
      if best then markPushes(game, focus, walkingCosts, previous, 9, best, destinations, {}) end
    end
  end
  return focus
end

function estimate.score(game, terrain)
  local balls, holes = {}, {}
  for color = 1, 6 do balls[color], holes[color] = {}, {} end
  local crates, plates, painters, goals, homes = {}, {}, {}, {}, {}
  local rings, rests, stars, targets, ammunition = {}, {}, {}, {}, {}
  local score, ballCount, shut = 0, 0, terrain.doors
  for at = 0, cellCount - 1 do
    local ground, object = game.ground[at], game.objects[at]
    if ground ~= 0 or object ~= 0 then
      local ball, pit = kindBallColor[object], kindPitColor[ground]
      if ball > 0 then balls[ball][#balls[ball] + 1] = at; ballCount = ballCount + 1 end
      if pit > 0 then holes[pit][#holes[pit] + 1] = at end
      if kindPaintColor[ground] > 0 then painters[#painters + 1] = at end
      if kindCrate[object] then
        if ground ~= 18 then crates[#crates + 1] = at end
      elseif terrain.plate[at] and ground == 18 then
        plates[#plates + 1] = at
      end
      if kindColorBlock[object] and not kindColorGoal[ground] then rings[#rings + 1] = at end
      if kindColorGoal[ground] and not rules.ShoveyGoalDone(ground, object) then rests[#rests + 1] = at end
      if kindHome[ground] then homes[#homes + 1] = at end
      if object == 19 then stars[#stars + 1] = at end
      if object == 28 then targets[#targets + 1] = at end
      if ground == 26 and bit.band(game.powers, rules.SHOVEY_AMMO) == 0 then ammunition[#ammunition + 1] = at end
      if ground == 13 and object ~= 0 then shut = false end
      if ground == 21 or ground == 56 or object == 40 then
        goals[#goals + 1] = at
        score = score + goalCost
      end
      if object == 40 then score = score + distance(at, game.player) end
      if ground == 29 or ground == 30 then score = score + 1 end
    end
  end
  if ballCount > 0 then score = score + #plates * 16 end
  local doorPieces = {}
  score = score + ballCost(game, terrain, balls, holes, painters, goals, shut, doorPieces)
  score = score + plateCost(terrain, crates, plates, goals, shut, doorPieces)
  for _, at in ipairs(rests) do
    score = score + goalCost + nearest(at, rings)
    goals[#goals + 1] = at
  end
  for _, at in ipairs(stars) do
    score = score + (goalCost + math.max(0, nearest(at, stars) - 1)) * (terrain.spare and 4 or 1)
    goals[#goals + 1] = at
  end
  if shut then score = score + doorCost(terrain, game.player, goals, homes, crates, balls, doorPieces) end
  score = score + targetCost(game, targets, ammunition, goals)
  local destinations = #goals > 0 and goals or homes
  return score + (terrain.spare and walkNearest(game, destinations) or nearest(game.player, destinations))
end

function estimate.useNative(implementation, queries)
  floorAllows = queries.ShoveyFloorAllows
  local positional, optimistic = {}, {}
  for kind = 0, 255 do
    optimistic[kind] = kindClosedDoor[kind] or kindGateColor[kind] >= 0 or kindMossColor[kind] >= 0 or
      kind == 21 or kind == 56 or kind == 25 or kind == 26 or kind == 33 or kind == 34 or kind == 35
    positional[kind] = kindMossColor[kind] >= 0 or kindGateColor[kind] >= 0 or
      kind == rules.SHOVEY_BEES
  end
  local fields = implementation(floorAllows, eventuallyAllows, lasting, positional, {
    optimistic = optimistic, pit = kindPitColor, ball = kindBallColor, colorGoal = kindColorGoal,
    colorBlock = kindColorBlock, home = kindHome, crate = kindCrate, paint = kindPaintColor,
    ballForColor = kindBallForColor, goalDone = rules.ShoveyGoalDone, shotStops = rules.ShoveyShotStops,
    lever = kindLever, remaining = rules.ShoveyRemaining,
    floorPermissions = queries.floorPermissions, dynamicFloor = queries.dynamicFloor,
  })
  estimate.focus = fields.focus
  estimate.score = fields.score
  pushField = fields.pushField
  walkField = function(game, blockage, bridges)
    local pair = fields.walkField(game, blockage)
    return pair[1], pair[2]
  end
end

return estimate
