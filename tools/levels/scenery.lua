-- Dress the board while keeping the route and its traversable area intact.
local rules = require("../../game/puzzle/rules")
local replay = require("../../game/puzzle/level_replay")
local data = require("./authoring")
local scenery = {}
local neighbor = rules.ShoveyNeighbor
local flowers, tufts, pebbles = 57, 58, 59
local mossWall, water, grass, sand, mossFloor = 63, 64, 77, 78, 103
local mushrooms, leaves, bluebells, lilyPads = 135, 136, 137, 138
local bush, pot, barrel, stump = 139, 140, 141, 142

local function trace(hex, route)
  local game, path, steps = data.game(hex, 1), {}, {}
  if not game or not data.validRoute(route) then return nil end
  local start = rules.ShoveyCopy(game)
  local function mark(frame)
    if frame.player >= 0 then path[frame.player], steps[frame.player] = true, true end
    for at = 0, 239 do
      local moved = frame.objects[at] ~= start.objects[at]
      if moved or frame.ground[at] ~= start.ground[at] then path[at] = true end
      if moved then steps[at] = true end
    end
  end
  mark(game)
  for action in string.gmatch(route, ".") do
    if game.won or game.lost then break end
    local direction = tonumber(action)
    if direction then
      local frames = {}
      local count = rules.ShoveyMoveFrames(game, direction, frames)
      for index = 1, count do mark(frames[index]) end
    elseif action == "f" then
      local at = neighbor(game.player, game.direction)
      while at >= 0 do
        path[at] = true
        if game.ground[at] == 12 or rules.ShoveySolidDecor(game.ground[at]) then break end
        at = neighbor(at, game.direction)
      end
    end
    replay.action(game, action)
    mark(game)
  end
  if game.won and not game.lost then return path, steps end
end

local function nearby(at, dx, dy)
  local x, y = at % 12 + dx, math.floor(at / 12) + dy
  if x >= 0 and x < 12 and y >= 0 and y < 20 then return y * 12 + x end
  return -1
end

local function roll(level, at, salt)
  return rules.ShoveyAnimalMix(bit.bxor(level * 7919 + at * 131 + salt * 104729, 0x5bd1e995)) % 1000
end

local function solid(board, at)
  if at < 0 then return true end
  local kind, tile = board.ground[at], board.tiles[at]
  return kind == 12 or rules.ShoveySolidDecor(kind) or rules.ShoveyBlockingDecoration(board.decorations[at]) or
    (kind == 0 and (tile == 12 or rules.ShoveySolidDecor(tile)))
end

local function floor(board, at)
  if at < 0 or board.ground[at] ~= 0 or board.decorations[at] ~= 0 then return false end
  local tile = board.tiles[at]
  return rules.ShoveyCosmeticTile(tile) and (tile < 57 or tile > 59)
end

local function corner(board, at)
  for side = 0, 3 do
    if solid(board, neighbor(at, side)) and solid(board, neighbor(at, (side + 1) % 4)) then return true end
  end
  return false
end

local function walled(board, at)
  for side = 0, 3 do if solid(board, neighbor(at, side)) then return true end end
  return false
end

local function grow(board, seen, queue)
  local head = 1
  while head <= #queue do
    local at = queue[head]
    head = head + 1
    for side = 0, 3 do
      local nextCell = neighbor(at, side)
      if not seen[nextCell] and not solid(board, nextCell) then
        seen[nextCell] = true
        queue[#queue + 1] = nextCell
      end
    end
  end
end

local function connectedWithout(board, at)
  local neighbors = {}
  for side = 0, 3 do
    local nextCell = neighbor(at, side)
    if not solid(board, nextCell) then neighbors[#neighbors + 1] = nextCell end
  end
  if #neighbors <= 1 then return true end
  local seen = { [at] = true, [neighbors[1]] = true }
  grow(board, seen, { neighbors[1] })
  for _, nextCell in ipairs(neighbors) do if not seen[nextCell] then return false end end
  return true
end

local function animals(board)
  local seen, queue = {}, {}
  for at = 0, 239 do
    local kind = board.ground[at]
    if rules.ShoveyAnimal(kind) and not rules.ShoveyFish(kind) then
      seen[at] = true
      queue[#queue + 1] = at
    end
  end
  grow(board, seen, queue)
  return seen
end

local function shores(board)
  local count = 0
  for at = 0, 239 do
    if board.tiles[at] == grass and board.ground[at] == 0 then
      local shore = false
      for dy = -1, 1 do
        for dx = -1, 1 do if board.tiles[nearby(at, dx, dy)] == water then shore = true end end
      end
      if shore then board.tiles[at], count = sand, count + 1 end
    end
  end
  return count
end

local function moss(board, level)
  local count = 0
  for at = 0, 239 do
    local kind, tile = board.ground[at], board.tiles[at]
    if rules.ShoveyButtonColor(kind) >= 0 or rules.ShoveyMossColor(kind) >= 0 or
      rules.ShoveyButtonColor(tile) >= 0 or rules.ShoveyMossColor(tile) >= 0 then return count end
  end
  for at = 0, 239 do
    if board.ground[at] == 0 and board.tiles[at] == 12 then
      local green = 0
      for dy = -1, 1 do
        for dx = -1, 1 do
          local near = nearby(at, dx, dy)
          if near >= 0 and near ~= at then
            local tile, decor = board.tiles[near], board.decorations[near]
            if tile == grass or tile == water or decor == flowers or decor == tufts or decor == rules.SHOVEY_TREE then
              green = green + 1
            end
          end
        end
      end
      local chance = 50 + math.min(4, green) * 45
      if board.tiles[neighbor(at, 0)] == mossWall or board.tiles[neighbor(at, 1)] == mossWall then chance = chance + 200 end
      if roll(level, at, 7) < chance then board.tiles[at], count = mossWall, count + 1 end
    end
  end
  for at = 0, 239 do
    if floor(board, at) and board.tiles[at] == 0 then
      local chance = corner(board, at) and 450 or 0
      for side = 0, 3 do if board.tiles[neighbor(at, side)] == mossWall then chance = chance + 250 end end
      if roll(level, at, 8) < chance then board.tiles[at], count = mossFloor, count + 1 end
    end
  end
  return count
end

local function landmarks(board, path, animalArea, level)
  local count, placed, open = 0, {}, 0
  local function canPlace(at)
    if not floor(board, at) or path[at] or animalArea[at] then return false end
    for dy = -1, 1 do
      for dx = -1, 1 do
        local near = nearby(at, dx, dy)
        if near >= 0 and near ~= at and rules.ShoveyBlockingDecoration(board.decorations[near]) then return false end
      end
    end
    return connectedWithout(board, at)
  end
  local function place(at, kind)
    board.decorations[at], placed[at], count = kind, true, count + 1
  end
  for at = 0, 239 do
    if floor(board, at) then open = open + 1 end
  end
  for at = 0, 239 do
    if board.ground[at] == 7 then
      for side = 0, 2, 2 do
        local nextCell = neighbor(at, side)
        if canPlace(nextCell) then place(nextCell, rules.SHOVEY_LANTERN) end
      end
    end
  end
  local budget = math.min(5, 1 + math.floor(open / 40))
  while count < budget do
    local best, score = nil, 1000
    for at = 0, 239 do
      local chance = roll(level, at, 11)
      if chance < score and corner(board, at) and canPlace(at) then best, score = at, chance end
    end
    if not best then break end
    local tile, choice = board.tiles[best], roll(level, best, 12)
    if tile == grass then
      place(best, choice < 450 and rules.SHOVEY_TREE or choice < 800 and bush or stump)
    elseif tile == sand then
      place(best, rules.SHOVEY_BOULDER)
    else
      place(best, choice < 400 and rules.SHOVEY_LANTERN or choice < 750 and pot or barrel)
    end
  end
  return count, placed
end

local function plant(tile, choice)
  if tile == grass then return choice < 400 and flowers or choice < 600 and bluebells or choice < 850 and tufts or mushrooms end
  if tile == sand then return pebbles end
  if tile == mossFloor then return choice < 600 and tufts or mushrooms end
  if tile == 0 then return choice < 600 and tufts or leaves end
end

local function smallPlants(board, level)
  local count = 0
  for at = 0, 239 do
    if floor(board, at) then
      local tile, wall = board.tiles[at], walled(board, at)
      local chance = 0
      if tile == grass then chance = wall and 170 or 12
      elseif tile == sand then chance = 220
      elseif tile == 0 or tile == mossFloor then chance = wall and 50 or 0 end
      if roll(level, at, 1) < chance then
        local kind = plant(tile, roll(level, at, 2))
        board.decorations[at], count = kind, count + 1
        if wall then
          for side = 0, 3 do
            local nextCell = neighbor(at, side)
            if floor(board, nextCell) and board.tiles[nextCell] == tile and walled(board, nextCell) and
              roll(level, nextCell, 3 + side) < 450 then
              board.decorations[nextCell], count = kind, count + 1
            end
          end
        end
      end
    end
  end
  for at = 0, 239 do
    if board.tiles[at] == water and board.decorations[at] == 0 and roll(level, at, 13) < 80 then
      board.decorations[at], count = lilyPads, count + 1
      for side = 0, 3 do
        local nextCell = neighbor(at, side)
        if board.tiles[nextCell] == water and board.decorations[nextCell] == 0 and roll(level, nextCell, 14 + side) < 300 then
          board.decorations[nextCell], count = lilyPads, count + 1
        end
      end
    end
  end
  return count
end

function scenery.dress(hex, route, level)
  local board = assert(data.readBoard(hex), "the board cannot be read")
  hex = data.hex(board)
  local path = assert(trace(hex, route), "the stored route does not win")
  local animalArea = animals(board)
  local shoreCount = shores(board)
  local mossCount = moss(board, level)
  local blocking, placed = landmarks(board, path, animalArea, level)
  local small = smallPlants(board, level)
  local dressed = data.hex(board)
  local dressedPath, steps = trace(dressed, route)
  assert(dressedPath, "the stored route does not win after dressing")
  return dressed, { shore = shoreCount, moss = mossCount, blocking = blocking, small = small, steps = steps, placed = placed }
end

return scenery
