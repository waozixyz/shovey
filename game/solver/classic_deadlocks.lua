local rules = require("../puzzle/rules")
local deadlocks = {}

local function trailWall(kind, waterMayBridge)
  return kind == 12 or kind == 63 or (kind == 64 and not waterMayBridge) or
    rules.ShoveyDrop(kind) or kind == 76 or rules.ShoveyBlockingDecoration(kind) or
    (kind >= 95 and kind <= 98) or kind == rules.SHOVEY_CAVE_WALL or rules.ShoveyShooter(kind)
end

-- Reverse a push from every pit or painter. Doors, crates and color changes
-- remain optimistic, and a crate can still turn water into a bridge.
function deadlocks.trailBallsBlocked(game)
  if bit.band(game.powers, rules.SHOVEY_TRAIL) == 0 then return false end
  local live, queue, balls = {}, {}, {}
  local waterMayBridge = false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local object, ground = game.objects[at], game.ground[at]
    if rules.ShoveyBallColor(object) > 0 then balls[#balls + 1] = at end
    if rules.ShoveyCrate(object) then waterMayBridge = true end
    if rules.ShoveyPitColor(ground) > 0 or rules.ShoveyPaintColor(ground) > 0 then
      live[at] = true
      queue[#queue + 1] = at
    end
  end
  if #balls == 0 then return false end
  local head = 1
  while head <= #queue do
    local to = queue[head]
    head = head + 1
    for side = 0, 3 do
      local from = rules.ShoveyNeighbor(to, side)
      local behind = rules.ShoveyNeighbor(from, side)
      if behind >= 0 and not live[from] then
        local ground = game.ground[from]
        if not trailWall(ground, waterMayBridge) and ground ~= 7 and ground ~= 8 and ground ~= 11 and
          not rules.ShoveyColorPortal(ground) and not trailWall(game.ground[behind], waterMayBridge) then
          live[from] = true
          queue[#queue + 1] = from
        end
      end
    end
  end
  for _, at in ipairs(balls) do
    if not live[at] then return true end
  end
  return false
end

local function lasting(kind, piece, waterMayBridge)
  if trailWall(kind, waterMayBridge) or rules.ShoveyLaserEmitter(kind) or
    kind == rules.SHOVEY_LASER_RECEIVER then return true end
  if piece == 10 then return false end
  return (kind >= 4 and kind <= 8) or kind == rules.SHOVEY_BOAT or rules.ShoveyColorGoal(kind)
end

function deadlocks.permanentWall(kind, waterMayBridge)
  return lasting(kind, 10, waterMayBridge)
end

-- Find cells that can reach a target by pushes on the starting board.
-- Pieces and doors can move out of the way while searching.
local function pulls(game, piece, queue, waterMayBridge)
  local live = {}
  for _, at in ipairs(queue) do live[at] = true end
  local head = 1
  while head <= #queue do
    local to = queue[head]
    head = head + 1
    for side = 0, 3 do
      local from = rules.ShoveyNeighbor(to, side)
      local behind = rules.ShoveyNeighbor(from, side)
      if behind >= 0 and not live[from] and not lasting(game.ground[from], piece, waterMayBridge) and
        not lasting(game.ground[behind], 10, waterMayBridge) then
        live[from] = true
        queue[#queue + 1] = from
      end
    end
  end
  return live
end

function deadlocks.prepare(game)
  local plates, crates = {}, 0
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if game.ground[at] == 18 then plates[#plates + 1] = at end
    if rules.ShoveyCrate(game.objects[at]) then crates = crates + 1 end
  end
  local checkCrates = crates > 0 and crates <= #plates
  return { crateLive = checkCrates and pulls(game, 9, plates, true), waterMayBridge = crates > 0 }
end

local function frozen(game, map, at, axis, held, goal)
  local function canPush(from, to)
    if from < 0 or to < 0 or held[from] or held[to] then return false end
    local piece = game.objects[at]
    if lasting(game.ground[from], 10, map.waterMayBridge) or
      lasting(game.ground[to], piece, map.waterMayBridge) then return false end
    if goal and not map.crateLive[to] then return false end
    return not rules.ShoveyMovable(game.objects[to]) or not frozen(game, map, to, 1 - axis, held, false)
  end
  local first = rules.ShoveyNeighbor(at, axis)
  local second = rules.ShoveyNeighbor(at, axis + 2)
  held[at] = true
  local stuck = not canPush(first, second) and not canPush(second, first)
  held[at] = nil
  return stuck
end

local function wall(game, at, side, waterMayBridge)
  local neighbor = rules.ShoveyNeighbor(at, side)
  return neighbor < 0 or lasting(game.ground[neighbor], 10, waterMayBridge)
end

function deadlocks.blocked(game, map)
  if deadlocks.trailBallsBlocked(game) then return true end
  local balls, pits, paint = {}, {}, {}
  local targets, shots = false, bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0
  local held = {}
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local object, ground = game.objects[at], game.ground[at]
    targets = targets or object == 28
    shots = shots or ground == 26
    local pit = rules.ShoveyPitColor(ground)
    local painter = rules.ShoveyPaintColor(ground)
    if pit > 0 then pits[pit] = true end
    if painter > 0 then paint[painter] = (paint[painter] or 0) + 1 end
    local color = rules.ShoveyBallColor(object)
    if color > 0 then
      balls[color] = (balls[color] or 0) + 1
      local water = map.waterMayBridge
      if (wall(game, at, 0, water) or wall(game, at, 2, water)) and
        (wall(game, at, 1, water) or wall(game, at, 3, water)) then
        return true
      end
    elseif map.crateLive and rules.ShoveyCrate(object) and ground ~= 18 then
      if not map.crateLive[at] or (frozen(game, map, at, 0, held, true) and
        frozen(game, map, at, 1, held, true)) then return true end
    end
  end
  if targets and not shots then return true end
  local needed, available = 0, 0
  for color = 1, 6 do
    if pits[color] then
      available = available + (paint[color] or 0)
    else
      needed = needed + (balls[color] or 0)
    end
  end
  return needed > available
end

function deadlocks.useNative(implementation)
  local config = { walls = {}, ball = {}, pit = {}, paint = {}, crate = {}, movable = {}, portal = {} }
  for water = 0, 1 do
    local walls = { {}, {}, {} }
    for kind = 0, 255 do
      walls[1][kind] = lasting(kind, 10, water == 1)
      walls[2][kind] = lasting(kind, 9, water == 1)
      walls[3][kind] = trailWall(kind, water == 1)
    end
    config.walls[water] = walls
  end
  for kind = 0, 255 do
    config.ball[kind], config.pit[kind] = rules.ShoveyBallColor(kind), rules.ShoveyPitColor(kind)
    config.paint[kind], config.crate[kind] = rules.ShoveyPaintColor(kind), rules.ShoveyCrate(kind)
    config.movable[kind], config.portal[kind] = rules.ShoveyMovable(kind), rules.ShoveyColorPortal(kind)
  end
  deadlocks.blocked = implementation(config)
end

return deadlocks
