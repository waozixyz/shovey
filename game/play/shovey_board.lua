local rules = require("../puzzle/rules")
local orientation = require("../ui/orientation")
local atlas = require("../ui/sprite_atlas")
local theme = require("../ui/shovey_theme")
local board = {}
local faces = { [0] = "left", "up", "right", "down" }
local fishNames = { "gold", "koi", "minnow" }
local wallKinds = {
  [12] = true, [14] = true, [62] = true, [63] = true, [76] = true,
  [95] = true, [96] = true, [97] = true, [98] = true, [127] = true,
  [128] = true, [129] = true, [130] = true, [164] = true,
}
local floorPatterns = { [77] = "grass", [64] = "water", [102] = "wood" }
local neighbor = rules.ShoveyNeighbor
local engineDirection = orientation.BoardEngineDirection

function board.layout(x, y, width, height, landscape, snap)
  local columns = landscape and rules.SHOVEY_HEIGHT or rules.SHOVEY_WIDTH
  local rows = landscape and rules.SHOVEY_WIDTH or rules.SHOVEY_HEIGHT
  local cell = math.min(width / columns, height / rows)
  if snap and cell >= 1 then
    cell = math.floor(cell)
  end
  local left = x + (width - columns * cell) / 2
  local top = y + (height - rows * cell) / 2
  if snap then
    left, top = math.floor(left), math.floor(top)
  end
  return { x = left, y = top, cell = cell, columns = columns, rows = rows, landscape = landscape, snap = snap }
end

function board.cellAt(grid, x, y)
  local column = math.floor((x - grid.x) / grid.cell)
  local row = math.floor((y - grid.y) / grid.cell)
  if column < 0 or column >= grid.columns or row < 0 or row >= grid.rows then
    return -1
  end
  return orientation.BoardLogicalIndex(row * grid.columns + column, grid.landscape)
end

function board.cellPosition(grid, at)
  local display = orientation.BoardDisplayIndex(at, grid.landscape)
  return grid.x + (display % grid.columns) * grid.cell,
    grid.y + math.floor(display / grid.columns) * grid.cell
end

local function wallAt(game, at, material, walls)
  if at < 0 then
    return false
  end
  if walls then return walls[at] end
  local ground = game.ground[at]
  if rules.ShoveyOpenDoor(ground) or (rules.ShoveyMossColor(ground) >= 0 and rules.ShoveyDoorOpen(game, at)) then
    return false
  end
  if material then
    return ground == material or game.tiles[at] == material
  end
  return wallKinds[ground] or wallKinds[game.tiles[at]]
end

local function wallMask(game, at, landscape, material, walls)
  local mask = 0
  local sides = {}
  for side = 0, 3 do
    sides[side] = neighbor(at, engineDirection(side, landscape))
    if wallAt(game, sides[side], material, walls) then
      mask = mask + 2 ^ side
    end
  end
  for side = 0, 3 do
    local other = (side + 1) % 4
    if bit.band(mask, 2 ^ side) ~= 0 and bit.band(mask, 2 ^ other) ~= 0 and
      not wallAt(game, neighbor(sides[side], engineDirection(other, landscape)), material, walls) then
      mask = mask + 16 * 2 ^ side
    end
  end
  return mask
end

function board.WallOverlay(game, kind, at, landscape)
  if kind == 63 and wallAt(game, at, 63) then
    return "moss-edge-" .. wallMask(game, at, landscape, 63)
  end
end

-- The moss edge of a cell stays the same until the board changes.
function board.mossEdge(layers, game, at, landscape)
  local moss = layers.moss or {}
  layers.moss = moss
  if moss[at] == nil then
    moss[at] = board.WallOverlay(game, 63, at, landscape) or false
  end
  return moss[at]
end

-- Changing a wall can only affect its own sprite and the eight cells
-- touching it, even when a distant plate opened the wall.
local function invalidateWall(masks, at, dirty)
  local width = rules.SHOVEY_WIDTH
  local column = at % width
  for row = at - width, at + width, width do
    if row >= 0 and row < rules.SHOVEY_CELLS then
      for cell = (column > 0 and row - 1 or row), (column < width - 1 and row + 1 or row) do
        masks[cell] = nil
        if dirty then dirty[cell] = true end
      end
    end
  end
end

local function checkWall(game, walls, at, reset, dirty)
  local ground = game.ground[at]
  local occupied = (wallKinds[ground] or wallKinds[game.tiles[at]]) and not rules.ShoveyOpenDoor(ground) and
    (rules.ShoveyMossColor(ground) < 0 or not rules.ShoveyDoorOpen(game, at, walls.pressed)) or false
  if walls[at] ~= occupied then
    walls[at] = occupied
    if not reset then invalidateWall(walls.masks, at, dirty) end
  end
  if dirty and ground == rules.SHOVEY_LASER_RECEIVER then
    dirty[at] = true
  end
end

-- Only an object entering or leaving a button can change the pressed
-- colours while the terrain stays fixed. Several buttons can share a colour.
local function buttonsChanged(game, changes)
  if not changes then return true end
  if changes.block then return false end
  if changes.terrain ~= false then return true end
  for index = 1, #changes do
    if rules.ShoveyButtonColor(game.ground[changes[index]]) >= 0 then return true end
  end
  return false
end

local function wallMasks(game, landscape, walls, dirty, changes)
  local reset = not walls.masks or walls.landscape ~= landscape
  if reset then walls.masks, walls.landscape = {}, landscape end
  if reset or not walls.pressed or buttonsChanged(game, changes) then
    walls.pressed = rules.ShoveyPressedButtons(game)
  end
  if changes and not reset then
    for index = 1, #changes do checkWall(game, walls, changes[index], reset, dirty) end
    for _, at in ipairs(changes.remote) do checkWall(game, walls, at, reset, dirty) end
    return
  end
  for at = 0, rules.SHOVEY_CELLS - 1 do checkWall(game, walls, at, reset, dirty) end
end

-- Movement rebuilds the affected cells, including the facing of each fish.
-- Between moves the sprite alone identifies its entire eight-tick cycle.
local cycles, sensors, fishFrames = {}, {}, {}
for tick = 0, 7 do
  sensors[tick] = "sensor-" .. (tick + 1)
  cycles[sensors[tick]] = sensors
end
for index, name in ipairs(fishNames) do
  local directions = {}
  fishFrames[rules.SHOVEY_FISH + index - 1] = directions
  for direction = 0, 3 do
    local frames = {}
    directions[direction] = frames
    for frame = 0, 3 do
      local sprite = "fish-" .. name .. "-" .. frame .. "-" .. faces[direction]
      frames[2 * frame], frames[2 * frame + 1] = sprite, sprite
      cycles[sprite] = frames
    end
  end
end

function board.KindSprite(game, kind, at, now, landscape, walls)
  if kind == 0 then return "tile-0" end
  local pattern = floorPatterns[kind]
  if pattern then
    local cut = 0
    if at >= 0 then
      cut = math.floor(at / rules.SHOVEY_WIDTH) % 4 * 4 + at % rules.SHOVEY_WIDTH % 4
    end
    return pattern .. "-floor-" .. cut
  end
  if at >= 0 and rules.ShoveyOpenDoor(game.ground[at]) then
    local floor = rules.ShoveyWallFloor(kind)
    if floor >= 0 then
      return board.KindSprite(game, floor, at, now, landscape)
    end
  end
  local moss = rules.ShoveyMossColor(kind)
  if moss >= 0 and at >= 0 and rules.ShoveyDoorOpen(game, at, walls and walls.pressed) then
    return moss == 0 and "door-open" or "moss-lowered-" .. (moss - 1)
  end
  if at >= 0 and wallKinds[kind] then
    -- Moss shares the stone's masonry; a separate material mask tapers its
    -- thin surface at ordinary stone and wraps around inside corners.
    local masks = walls and walls.masks
    local mask = masks and masks[at]
    if not mask then
      mask = wallMask(game, at, landscape, nil, walls)
      if masks then masks[at] = mask end
    end
    return "wall-" .. (kind == 63 and 12 or kind) .. "-" .. mask
  end
  if kind == rules.SHOVEY_LASER_RECEIVER and at >= 0 and rules.ShoveyLaserLit(game, at) then
    return "tile-157"
  end
  local color = rules.ShoveyGateColor(kind)
  if color >= 0 then
    local open = rules.ShoveyGateStartsOpen(kind)
    if at >= 0 then
      open = rules.ShoveyGateOpen(game, at)
    end
    if open then
      return color == 0 and "gate-open" or "gate-open-" .. (color - 1)
    end
    return "tile-" .. (color == 0 and 92 or 107 + (color - 1) * 3)
  end
  if rules.ShoveyAnimal(kind) then
    local direction = engineDirection(1, landscape)
    if at >= 0 and game.light_from[at] < 4 then
      direction = game.light_from[at]
    end
    local facing = faces[direction]
    if rules.ShoveyFish(kind) then
      return fishFrames[kind][direction][math.floor(now * 10) % 8]
    end
    if kind == rules.SHOVEY_DOG then
      return "dog-" .. facing
    end
    return (kind == rules.SHOVEY_CRAB and "crab-" or "turtle-") .. facing
  end
  if kind == 22 or kind == 24 or kind == 41 or kind == 42 then
    return sensors[math.floor(now * 10) % 8]
  end
  return "tile-" .. (kind == 43 and 31 or kind)
end

function board.PlayerSprite(game, landscape, skin)
  local facing = game.direction
  if game.moves == 0 or facing < 0 or facing > 3 then
    facing = engineDirection(1, landscape)
  end
  local state = bit.band(game.powers, rules.SHOVEY_CHARGED) ~= 0 and "charged-" or "player-"
  local prefix = skin and skin > 0 and "skin-" .. skin .. "-" or ""
  return prefix .. state .. faces[facing]
end

local function abyss(game, at)
  return at >= 0 and (game.tiles[at] == rules.SHOVEY_PIT or game.ground[at] == rules.SHOVEY_PIT)
end

local function lava(game, at)
  return at >= 0 and game.tiles[at] == rules.SHOVEY_LAVA
end

local function cliffs(game, at, landscape, open)
  local edges, corners = 0, 0
  local sides = {}
  for side = 0, 3 do
    sides[side] = neighbor(at, engineDirection(side, landscape))
    if not open(game, sides[side]) then
      edges = edges + 2 ^ side
    end
  end
  for corner = 0, 3 do
    local vertical = corner < 2 and 1 or 3
    local horizontal = corner % 2 * 2
    local first, second = sides[vertical], sides[horizontal]
    if open(game, first) and open(game, second) then
      local diagonal = neighbor(first, engineDirection(horizontal, landscape))
      if diagonal >= 0 and not open(game, diagonal) then
        corners = corners + 2 ^ corner
      end
    end
  end
  return edges, corners
end

local function adjacentFloor(game, at, arrow)
  for side = 0, 3 do
    local adjacent = neighbor(at, side)
    if adjacent >= 0 then
      local tile = game.tiles[adjacent]
      if arrow then
        if tile == 77 or rules.ShoveyMaterialFloor(tile) then
          return tile
        end
      elseif rules.ShoveyCosmeticTile(tile) and (tile < 57 or tile > 59) then
        return tile
      end
    end
  end
  return 0
end

-- The player is drawn separately, but standing on a gate can also change
-- the gate sprite and any beams crossing it. Animation and orientation are
-- invalidated independently by the view.
local function onGate(game)
  local at = game.player
  return at >= 0 and (rules.ShoveyGateColor(game.ground[at]) >= 0 or
    rules.ShoveyGateColor(game.tiles[at]) >= 0 or rules.ShoveyGateColor(game.objects[at]) >= 0 or
    rules.ShoveyGateColor(game.decorations[at]) >= 0)
end

local animated = { [22] = true, [24] = true, [41] = true, [42] = true }
for kind = rules.SHOVEY_FISH, rules.SHOVEY_FISH + #fishNames - 1 do animated[kind] = true end

local lavaSuffix = { [0] = "", "-1", "-2", "-3" }

local function cellLayers(layers, game, at, now, landscape, walls)
  local floors, grounds, decorations, objects = layers[1], layers[2], layers[3], layers[4]
  local base, ground = game.tiles[at], game.ground[at]
  local decoration, object = game.decorations[at], game.objects[at]
  floors[at] = base == 0 and "tile-0" or board.KindSprite(game, base, at, now, landscape, walls)
  if base == rules.SHOVEY_PIT or ground == rules.SHOVEY_PIT then
    local edges, corners = cliffs(game, at, landscape, abyss)
    floors[at] = "abyss-edge-" .. edges
    grounds[at] = corners > 0 and "abyss-corner-" .. corners or nil
  elseif base == rules.SHOVEY_LAVA then
    local edges, corners = cliffs(game, at, landscape, lava)
    layers.lava = layers.lava or {}
    layers.lava[at] = "lava-edge-" .. edges
    floors[at] = layers.lava[at] .. lavaSuffix[math.floor(now * 1.5) % 4]
    grounds[at] = corners > 0 and "abyss-corner-" .. corners or nil
  elseif ground ~= 0 and ground ~= base and ground ~= rules.SHOVEY_BOAT and
    not (decoration == ground and rules.ShoveyBlockingDecoration(ground)) and not rules.ShoveyAnimal(ground) then
    grounds[at] = board.KindSprite(game, ground, at, now, landscape, walls)
  end
  local arrow = base ~= 0 and rules.ShoveyArrow(base) >= 0
  if arrow or (base ~= 0 and rules.ShoveyPitColor(base) > 0) then
    floors[at] = board.KindSprite(game, adjacentFloor(game, at, arrow), at, now, landscape)
    grounds[at] = board.KindSprite(game, base, at, now, landscape)
  end
  if decoration ~= 0 then
    decorations[at] = board.KindSprite(game, decoration, at, now, landscape)
  end
  if object == 0 and ground ~= 0 and rules.ShoveyAnimal(ground) then
    object = ground
  end
  if object ~= 0 then
    objects[at] = board.KindSprite(game, object, at, now, landscape)
  end
  if animated[base] or animated[ground] or animated[decoration] or animated[object] then
    -- Fish on water advance at half the sensor rate, only in the object layer.
    if base ~= 64 or ground ~= object or not rules.ShoveyFish(ground) or animated[decoration] then
      layers.mixedAnimation = true
    end
    return true
  end
end

local function startLayers(game, landscape, walls)
  wallMasks(game, landscape, walls)
  return { {}, {}, {}, {}, animated = {}, boats = {}, objectCells = {} }
end

local function fillLayers(layers, game, now, landscape, walls, first, last)
  for at = first, last do
    -- Terrain changes rebuild the layers. Keep the first eight boats in draw order.
    if game.ground[at] == rules.SHOVEY_BOAT and #layers.boats < 8 then
      layers.boats[#layers.boats + 1] = at
    end
    if cellLayers(layers, game, at, now, landscape, walls) then
      layers.animated[#layers.animated + 1] = at
    end
    if layers[4][at] then layers.objectCells[#layers.objectCells + 1] = at end
  end
end

function board.layers(game, now, landscape, walls)
  walls = walls or {}
  local layers = startLayers(game, landscape, walls)
  fillLayers(layers, game, now, landscape, walls, 0, rules.SHOVEY_CELLS - 1)
  if layers.lava then layers.lavaPhase = math.floor(now * 1.5) % 4 end
  layers.tick = math.floor(now * 10)
  return layers
end

-- Keep overlapping glides in board order even when several moves land
-- between draws. Only a change in occupancy affects the draw list.
local function refreshCell(layers, game, at, now, landscape, walls)
  local previous = layers[4][at]
  layers[2][at], layers[3][at], layers[4][at] = nil, nil, nil
  local moving = cellLayers(layers, game, at, now, landscape, walls)
  layers.movedObjects = layers.movedObjects or {}
  layers.movedObjects[at] = true
  if (previous == nil) ~= (layers[4][at] == nil) then
    local cells, index = layers.objectCells, 1
    while cells[index] and cells[index] < at do index = index + 1 end
    if previous then table.remove(cells, index) else table.insert(cells, index, at) end
  end
  return moving
end

-- Which cells of the kept floor need new sprites since the board was last drawn.
local function repaintCells(layers, cells)
  if not layers.changes then return end
  local list = layers.repainted
  if not list or list.drawn or list.to ~= layers.changes then
    list = { from = layers.changes }
    layers.repainted = list
  end
  for at in pairs(cells) do list[#list + 1] = at end
  layers.changes = layers.changes + 1
  list.to = layers.changes
end

-- The edge of a pit or of lava and the floor under an arrow or a colored hole show
-- what lies in the cells around them. No other cell looks at its neighbors.
local function addAround(cells, game, at)
  local column = at % rules.SHOVEY_WIDTH
  for row = at - rules.SHOVEY_WIDTH, at + rules.SHOVEY_WIDTH, rules.SHOVEY_WIDTH do
    if row >= 0 and row < rules.SHOVEY_CELLS then
      for cell = column > 0 and row - 1 or row, column < rules.SHOVEY_WIDTH - 1 and row + 1 or row do
        local base = game.tiles[cell]
        if base == rules.SHOVEY_PIT or base == rules.SHOVEY_LAVA or game.ground[cell] == rules.SHOVEY_PIT or
          (base ~= 0 and (rules.ShoveyArrow(base) >= 0 or rules.ShoveyPitColor(base) > 0)) then cells[cell] = true end
      end
    end
  end
end

-- Keep the changing cells in board order.
local function listAnimated(layers, at, moving)
  local cells, index = layers.animated, 1
  while cells[index] and cells[index] < at do index = index + 1 end
  if cells[index] == at then
    if not moving then table.remove(cells, index); return true end
  elseif moving then table.insert(cells, index, at) end
end

-- Update LAYERS after a move, or answer nil when they have to be made anew. A push
-- alone changes the object sprites, any walls held open by objects, and receivers
-- along redirected beams. New ground also changes the cliffs, arrows and floors
-- around it.
function board.afterMove(layers, before, game, now, landscape, walls, changes)
  local gate = before.player ~= game.player and (onGate(before) or onGate(game))
  -- Most steps of a slide change nothing but the place of Shovey.
  if not gate and before ~= game and before.ground == game.ground and before.objects == game.objects then return layers end
  changes = changes or rules.ShoveyChanges(before, game)
  if #changes > 0 or gate then
    if not changes.block then layers.reacting = nil end
    local dirty = {}
    for index = 1, #changes do
      local at = changes[index]
      dirty[at] = true
      if changes.terrain then
        -- Boats and lava keep lists of their own.
        if before.ground[at] == rules.SHOVEY_BOAT or game.ground[at] == rules.SHOVEY_BOAT or
          (layers.lava ~= nil and layers.lava[at] ~= nil) ~= (game.tiles[at] == rules.SHOVEY_LAVA) then return nil end
        addAround(dirty, game, at)
      end
    end
    layers.ready, layers.crossing = nil, nil
    local own = 0
    for _ in pairs(dirty) do own = own + 1 end
    wallMasks(game, landscape, walls, dirty, changes)
    -- Moss keeps its edges unless the ground changed or a wall opened or closed.
    for _ in pairs(dirty) do own = own - 1 end
    if own ~= 0 or changes.terrain or gate then layers.moss = nil end
    if changes.terrain or gate then
      for _, at in ipairs(changes.remote) do dirty[at] = true end
      if before.player >= 0 then dirty[before.player] = true end
      if game.player >= 0 then dirty[game.player] = true end
    end
    local repaint
    for at in pairs(dirty) do
      local floor, ground, decor = layers[1][at], layers[2][at], layers[3][at]
      local moving = refreshCell(layers, game, at, now, landscape, walls)
      -- What still moves decides how often all of it is drawn.
      if (changes.terrain or gate) and listAnimated(layers, at, moving) and layers.mixedAnimation then return nil end
      if floor ~= layers[1][at] or ground ~= layers[2][at] or decor ~= layers[3][at] then
        repaint = repaint or {}
        repaint[at] = true
      end
    end
    -- Objects draw over the cached terrain. A button or beam can change it too.
    if repaint then repaintCells(layers, repaint) end
    layers.steps = (layers.steps or 0) + 1
  end
  return layers
end

-- A block that moved on its own changes only its CELLS in place. Answers nil when
-- the layers have to be made anew. Blocks press no button and react to nothing.
function board.afterBlocks(layers, cells, game, now, landscape, walls)
  layers.reacting = layers.reacting or rules.ShoveyReacting(game)
  cells.terrain, cells.remote, cells.block = true, layers.reacting, true
  return board.afterMove(layers, game, game, now, landscape, walls, cells)
end

-- An animal that swims or walks on changes the cell it leaves and the one it
-- enters, and the receivers of a beam it may have blocked. REACTING lists the
-- cells that react to others, if known.
function board.afterAnimals(layers, steps, game, now, landscape, walls, reacting)
  layers.crossing = nil
  local dirty, changes = {}, reacting and { remote = reacting }
  for to, from in pairs(steps) do
    dirty[to], dirty[from] = true, true
    if changes then changes[#changes + 1], changes[#changes + 2] = to, from end
  end
  local cells = {}
  for at in pairs(dirty) do cells[at] = true end
  wallMasks(game, landscape, walls, dirty, changes)
  local more = false
  for at in pairs(dirty) do
    more = more or not cells[at]
    cells[at] = refreshCell(layers, game, at, now, landscape, walls) or false
  end
  for at, moving in pairs(cells) do listAnimated(layers, at, moving) end
  if more then
    layers.moss = nil
    repaintCells(layers, cells)
  end
  layers.steps = (layers.steps or 0) + 1
end

-- Moves and rule ticks invalidate changed boards. Between those changes only
-- the sensors, fish and lava need new sprites as the animation clock advances.
function board.animate(layers, game, now, landscape)
  -- Lava's shoreline and corners change only with terrain. Its clock can
  -- advance between two sensor ticks, including on the departing island.
  if layers.lava then
    local phase = math.floor(now * 1.5) % 4
    if phase ~= layers.lavaPhase then
      local suffix = lavaSuffix[phase]
      for at, edge in pairs(layers.lava) do layers[1][at] = edge .. suffix end
      layers.lavaPhase = phase
    end
  end
  if #layers.animated == 0 then return end
  local tick = math.floor(now * 10)
  if tick == layers.tick then return end
  local previous = layers.tick
  layers.tick = tick
  local phase = tick % 8
  if not layers.mixedAnimation then
    if math.floor(previous / 2) == math.floor(tick / 2) then return end
    local objects = layers[4]
    for _, at in ipairs(layers.animated) do
      objects[at] = cycles[objects[at]][phase]
    end
    return
  end
  for _, at in ipairs(layers.animated) do
    for layer = 1, 4 do
      local sprites = layers[layer]
      local frames = cycles[sprites[at]]
      if frames then sprites[at] = frames[phase] end
    end
  end
end

-- The departing island is frozen until the slide ends. Its sprites still
-- follow the animation clock, including lava between sensor ticks.
function board.crossingLayers(edge, now, landscape)
  if not edge.layers or edge.landscape ~= landscape then
    edge.layers = board.layers(edge.previous, now, landscape)
    edge.landscape = landscape
  elseif edge.layers.lava or #edge.layers.animated > 0 then
    board.animate(edge.layers, edge.previous, now, landscape)
  end
  return edge.layers
end

local BOAT_HOP = 0.08

-- The boat has a front view for sailing down the screen and a side view for
-- sailing to the right. SEAT is where Shovey sits, in pixels of the picture.
local BOAT_SCALE = 0.01
local boatViews = {
  [false] = { name = "front", x = 112.5, y = 297.5 },
  [true] = { name = "side", x = 277.5, y = 296 },
}

local function boatView(landscape)
  local boat = boatViews[landscape and true or false]
  if not boat.image then
    local function picture(name)
      local image = love.graphics.newImage("assets/shovey/boat/" .. name .. ".png", { mipmaps = true })
      image:setFilter("linear", "linear")
      image:setMipmapFilter("linear")
      return image
    end
    boat.image, boat.rail = picture(boat.name), picture(boat.name .. "-rail")
  end
  return boat
end

-- Where Shovey sits in the boat, which lies beside the pier with its bow to the open sea.
-- It sails on along the pier: down the screen in portrait, to the right in landscape.
function board.boatPosition(grid, at, sail)
  local x, y = board.cellPosition(grid, at)
  local way = math.max(0, ((sail or 0) - BOAT_HOP) / (1 - BOAT_HOP))
  local travel = 14 * way * way * grid.cell
  if grid.landscape then return x + 0.5 * grid.cell + travel, y - 0.25 * grid.cell end
  return x + 1.02 * grid.cell, y + 0.5 * grid.cell + travel
end

-- The place on the screen that the whole boat takes: left, top, width, height.
function board.boatBounds(grid, at)
  local boat, x, y = boatView(grid.landscape), board.boatPosition(grid, at)
  local scale = grid.cell * BOAT_SCALE
  return x - boat.x * scale, y - boat.y * scale, boat.image:getWidth() * scale, boat.image:getHeight() * scale
end

-- Foam that leaves the bow and widens on both sides. POINTS go from the bow to
-- the stern for a wave that has just begun and for one that fades, in cells.
local waves = {
  [false] = { { { 0.12, 1.42, 0.55, 1.05, 0.95, 0.35, 1.1, -0.5 }, { 0.4, 1.35, 1.2, 0.75, 1.9, -0.35, 2.3, -1.9 } } },
  [true] = { { { 1.6, 0.55, 0.6, 1.02, -1, 1.08, -2.6, 0.95 }, { 1.5, 0.95, 0.1, 1.5, -2.2, 1.65, -4.6, 1.5 } },
    { { -2.5, 0.35, -2.9, 0.3, -3.2, 0.25, -3.5, 0.2 }, { -2.9, 0.1, -3.6, -0.05, -4.3, -0.15, -5, -0.2 } } },
}

local function drawFoam(landscape, x, y, cell, time, sailing)
  local graphics = love.graphics
  for _, wave in ipairs(waves[landscape and true or false]) do
    local young, old = wave[1], wave[2]
    for index = 0, 2 do
      local t = (time * 0.45 + index / 3) % 1
      -- It swells quickly and fades slowly, and only while the boat moves.
      graphics.setColor(0.9, 1, 1, sailing * 0.75 * math.min(1, t * 6) * (1 - t))
      graphics.setLineWidth(cell * (0.05 + 0.05 * t))
      for side = landscape and 1 or -1, 1, 2 do
        local points = {}
        for at = 1, #young, 2 do
          points[at] = x + side * (young[at] + (old[at] - young[at]) * t) * cell
          points[at + 1] = y + (young[at + 1] + (old[at + 1] - young[at + 1]) * t) * cell
        end
        graphics.line(points)
      end
    end
  end
  graphics.setLineWidth(1)
end

local function playerSprite(layers, game, landscape, skin)
  local actor = layers.actor
  local facing = game.moves == 0 and -1 or game.direction
  if not actor or actor.facing ~= facing or actor.powers ~= game.powers or
    actor.landscape ~= landscape or actor.skin ~= skin then
    actor = { facing = facing, powers = game.powers, landscape = landscape, skin = skin,
      name = board.PlayerSprite(game, landscape, skin) }
    layers.actor = actor
  end
  return actor.name
end

local function drawBoats(sheet, game, grid, layers, player, skin, time, sail)
  local cell, landscape = grid.cell, grid.landscape
  local boat = boatView(landscape)
  local scale = cell * BOAT_SCALE
  for _, at in ipairs(layers.boats) do
    local aboard = sail and player and at == game.player
    local x, y = board.boatPosition(grid, at, aboard and sail)
    local sailing = aboard and math.max(0, math.min(1, (sail - BOAT_HOP) / 0.2)) or 0
    -- A shadow on the water, foam under way, and the sea lifts the boat a little.
    love.graphics.setColor(0, 0.17, 0.25, 0.3)
    if landscape then love.graphics.ellipse("fill", x - 0.6 * cell, y + 0.86 * cell, 2.2 * cell, 0.26 * cell)
    else love.graphics.ellipse("fill", x, y + 0.55 * cell, 0.98 * cell, 0.82 * cell) end
    -- The foam is full once the boat has left the pier.
    local speed = aboard and math.max(0, math.min(1, (sail - 0.25) / 0.25)) or 0
    if speed > 0 then drawFoam(landscape, x, y, cell, time, speed) end
    local lift = math.sin(time * 1.3) * (0.02 + 0.03 * sailing) * cell
    local roll = math.sin(time * 1.7) * (0.008 + 0.02 * sailing)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(boat.image, x, y + lift, roll, scale, scale, boat.x, boat.y)
    if aboard then
      -- Shovey hops into the boat, sits behind its rail and looks ahead.
      local hop, rider = math.min(1, sail / BOAT_HOP), cell * 1.1
      local sprite = hop < 1 and playerSprite(layers, game, landscape, skin) or
        board.PlayerSprite({ direction = 3, moves = 1, powers = game.powers }, landscape, skin)
      local from = neighbor(at, (game.direction + 2) % 4)
      local riderX, riderY = x, y + lift
      if hop < 1 and from >= 0 then
        local startX, startY = board.cellPosition(grid, from)
        local eased = hop * (2 - hop)
        riderX = startX + cell / 2 + (x - startX - cell / 2) * eased
        riderY = startY + cell / 2 + (riderY - startY - cell / 2) * eased - math.sin(math.pi * hop) * cell * 1.1
        rider = cell + (rider - cell) * eased
      end
      atlas.draw(sheet, sprite, landscape, riderX - rider / 2, riderY - rider / 2, rider, rider)
      if hop > 0.85 then love.graphics.draw(boat.rail, x, y + lift, roll, scale, scale, boat.x, boat.y) end
    end
  end
end

-- Ground cover the player walks over stays low: two or three small sparse
-- clumps of the same sprite per cell instead of a full solid tile, so
-- flowers, mushrooms and ferns read as passable floor rather than walls.
local lowDecor = { [57] = true, [58] = true, [59] = true, [135] = true,
  [136] = true, [137] = true, [138] = true, [161] = true }
local lowSpots = { { 0.03, 0.42, 0.38 }, { 0.42, 0.56, 0.32 }, { 0.68, 0.36, 0.28 } }

-- Keep the four corners legible against both pale planks and dark stone.
local function crateTarget(x, y, cell)
  theme.box(x + cell * 0.06, y + cell * 0.06, cell * 0.88, cell * 0.88, 0x25180f, nil, cell * 0.15, 0.70)
  local mark = math.max(1, math.floor(cell * 0.085))
  local inset, arm = math.floor(cell * 0.14), math.floor(cell * 0.27)
  theme.color(0xffe487)
  for side = 0, 1 do
    for row = 0, 1 do
      local left = x + (side == 0 and inset or cell - inset - mark)
      local top = y + (row == 0 and inset or cell - inset - mark)
      love.graphics.rectangle("fill", left - side * (arm - mark), top, arm, mark)
      love.graphics.rectangle("fill", left, top - row * (arm - mark), mark, arm)
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- One soft glow and a few faint sparks show that the house is open.
local function homeGlow(x, y, cell, time)
  local pulse = 0.5 + 0.5 * math.sin(time * 2)
  theme.color(0xffd24b, 0.16 + pulse * 0.08)
  love.graphics.circle("fill", x + cell / 2, y + cell / 2, cell * (0.56 + pulse * 0.04))
  for i = 0, 2 do
    local t = (time * 0.35 + i / 3) % 1
    theme.color(0xffe9a3, 0.6 * math.sin(math.pi * t))
    love.graphics.circle("fill", x + cell * (0.1 + 0.4 * i), y + cell * (0.9 - 0.95 * t), cell * 0.03)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

local function cellCorner(grid, at)
  local width = rules.SHOVEY_WIDTH
  local column, row = at % width, math.floor(at / width)
  if grid.landscape then column, row = row, width - 1 - column end
  return grid.x + column * grid.cell, grid.y + row * grid.cell
end

-- A crate stands out from the planks below it.
local function crateShade(x, y, cell)
  theme.box(x + cell * 0.05, y + cell * 0.08, cell * 0.90, cell * 0.91, 0x281608, nil, cell * 0.12, 0.74)
  love.graphics.setColor(1, 1, 1, 1)
end

local function drawCell(sheet, game, grid, layers, layer, at, time, glides)
  local name = layers[layer][at]
  if not name then return end
  local cell, landscape = grid.cell, grid.landscape
  local x, y = cellCorner(grid, at)
  local glide = layer == 4 and glides and glides[at]
  if glide then
    local sx, sy = board.cellPosition(grid, glide.from)
    local t = glide.progress
    local eased = t * t * (3 - 2 * t)
    x, y = sx + (x - sx) * eased, sy + (y - sy) * eased
    if not rules.ShoveyFish(game.ground[at]) then y = y - cell * 0.32 * t * (1 - t) end
  end
  local low = layer == 3 and lowDecor[game.decorations[at]]
  if name == "tile-18" and cell >= 12 then
    crateTarget(x, y, cell)
  elseif not low then
    if name == "tile-9" and game.tiles[at] == 102 then
      crateShade(x, y, cell)
    end
    atlas.draw(sheet, name, landscape, x, y, cell, cell)
  end
  local surface = layer == 1 and game.tiles or layer == 2 and game.ground
  if surface and surface[at] == 63 then
    local overlay = board.mossEdge(layers, game, at, landscape)
    if overlay then atlas.draw(sheet, overlay, landscape, x, y, cell, cell) end
  end
  if low then
    for index = 0, 1 + at % 2 do
      local spot = lowSpots[1 + (at + index) % #lowSpots]
      atlas.draw(sheet, name, landscape, x + spot[1] * cell, y + spot[2] * cell, spot[3] * cell, spot[3] * cell)
    end
  end
end

-- An open house glows above the floor, walls and plants and below the objects.
local function drawHome(sheet, grid, at, time)
  local x, y = cellCorner(grid, at)
  homeGlow(x, y, grid.cell, time)
  atlas.draw(sheet, "tile-7", grid.landscape, x, y, grid.cell, grid.cell)
end

-- Floors, walls and plants stay put between changes of the board. A kept board
-- collects them once and draws each layer with one call per picture.
local drawnAlone = { ["tile-7"] = true, ["tile-9"] = true, ["tile-18"] = true }

local function addSprite(kept, slot, sheet, name, landscape, x, y, size)
  local sprite = atlas.sprite(sheet, name, landscape)
  local batches = kept.batches[slot]
  local batch = batches[sprite.image]
  if not batch then
    batch = love.graphics.newSpriteBatch(sprite.image, rules.SHOVEY_CELLS)
    batches[sprite.image] = batch
  end
  local unused = kept.unused[batch]
  local id = unused and table.remove(unused)
  if id then batch:set(id, sprite.quad, x, y, 0, size / sprite.width, size / sprite.height)
  else id = batch:add(sprite.quad, x, y, 0, size / sprite.width, size / sprite.height) end
  return batch, id
end

-- Put the still sprites of one cell into the batches and remember their places.
local function placeCell(kept, sheet, game, grid, layers, layer, at, name)
  local cell, landscape = grid.cell, grid.landscape
  local x, y = cellCorner(grid, at)
  local slot = 2 * layer - 1
  local placed = { name = name }
  if layer == 3 and lowDecor[game.decorations[at]] then
    placed.special = true
    for index = 0, 1 + at % 2 do
      local spot = lowSpots[1 + (at + index) % #lowSpots]
      placed[2 * index + 1], placed[2 * index + 2] = addSprite(kept, slot, sheet, name, landscape,
        x + spot[1] * cell, y + spot[2] * cell, spot[3] * cell)
    end
  else
    placed[1], placed[2] = addSprite(kept, slot, sheet, name, landscape, x, y, cell)
    local surface = layer == 1 and game.tiles or layer == 2 and game.ground
    if surface and surface[at] == 63 then
      placed.special = true
      local overlay = board.mossEdge(layers, game, at, landscape)
      kept.moss[at] = overlay
      if overlay then placed[3], placed[4] = addSprite(kept, slot + 1, sheet, overlay, landscape, x, y, cell) end
    end
  end
  kept.placed[layer][at] = placed
end

local function startCollect(kept, grid, layers)
  kept.layers, kept.changes = layers, layers.changes
  kept.x, kept.y, kept.cell, kept.landscape = grid.x, grid.y, grid.cell, grid.landscape
  kept.moss, kept.alone = {}, { {}, {}, {} }
  kept.placed, kept.unused, kept.still = { {}, {}, {} }, {}, { {}, {}, {} }
  for slot = 1, 7 do
    for _, batch in pairs(kept.batches[slot]) do batch:clear() end
  end
  kept.objects, kept.objectNext, kept.gliding = {}, 1, nil
  kept.moving, kept.shaded = {}, {}
  -- A sensor or fish can animate above a static floor. Keep each sprite
  -- in its own layer and start live drawing at the first changing one.
  kept.movingLayer, kept.homes = 4, {}
  kept.batchLava, kept.lavaNext = layers.lava ~= nil, {}
  kept.upperMoves, kept.upperReady = false, false
end

-- Budget occupied cells. Empty stretches on the upper layers need no sprites
-- and can be skipped without yielding to another preparation step.
local function collectCells(kept, sheet, game, grid, layers, layer, first, budget)
  local alone, sprites = kept.alone[layer], layers[layer]
  for at = first, rules.SHOVEY_CELLS - 1 do
    local name = sprites[at]
    if name and not (layer == 1 and kept.openSea and game.tiles[at] == 64) then
      local lava = layer == 1 and layers.lava and layers.lava[at]
      local moving = cycles[name] or lava
      if moving or drawnAlone[name] then
        -- Keep cell order when a different animation shares the floor.
        if layer == 1 and not lava then kept.batchLava = false end
        if moving and layer > 1 then kept.upperMoves = true end
        if moving and layer < kept.movingLayer then kept.movingLayer = layer end
        if name == "tile-7" then kept.homes[#kept.homes + 1] = at end
        alone[#alone + 1] = at
        kept.still[layer][at] = false
      else
        placeCell(kept, sheet, game, grid, layers, layer, at, name)
      end
      budget = budget - 1
      if budget == 0 then return at + 1 end
    end
  end
  return rules.SHOVEY_CELLS
end

local function collectPart(kept, sheet, game, grid, state)
  state.cell = collectCells(kept, sheet, game, grid, state.layers, state.layer, state.cell, 2)
  if state.cell == rules.SHOVEY_CELLS then state.layer, state.cell = state.layer + 1, 0 end
end

local function collect(kept, sheet, game, grid, layers)
  startCollect(kept, grid, layers)
  for layer = 1, 3 do collectCells(kept, sheet, game, grid, layers, layer, 0, rules.SHOVEY_CELLS) end
  kept.edges = layers.moss
end

-- Give one cell its new sprites. Sprites drawn on their own need a new list.
local function replaceCell(kept, sheet, game, grid, layers, at)
  -- A name says what the cell shows, except for moss with its edges and low decorations.
  local same = {}
  for layer = 1, 3 do
    local name, placed = layers[layer][at], kept.placed[layer][at]
    if (name and (cycles[name] or drawnAlone[name])) or (layer == 1 and layers.lava and layers.lava[at]) or
        kept.still[layer][at] == false then return false end
    same[layer] = placed and placed.name == name and not placed.special
    if placed and not same[layer] then
      for index = 1, #placed, 2 do
        local batch, id = placed[index], placed[index + 1]
        batch:set(id, 0, 0, 0, 0, 0)
        kept.unused[batch] = kept.unused[batch] or {}
        table.insert(kept.unused[batch], id)
      end
      kept.placed[layer][at] = nil
    end
  end
  kept.moss[at] = nil
  for layer = 1, 3 do
    local name = layers[layer][at]
    if name and not same[layer] then placeCell(kept, sheet, game, grid, layers, layer, at, name) end
  end
  return true
end

-- Whether the kept sprites can show this board, and whether some were replaced.
local function current(kept, sheet, game, grid, layers)
  if kept.layers ~= layers or kept.x ~= grid.x or kept.y ~= grid.y or kept.cell ~= grid.cell or
    kept.landscape ~= grid.landscape then return false end
  local cells
  if kept.changes ~= layers.changes then
    local list = layers.repainted
    if not list or list.from ~= kept.changes or list.to ~= layers.changes then return false end
    cells = {}
    for index = 1, #list do cells[list[index]] = true end
    list.drawn, kept.changes = true, layers.changes
  end
  if kept.edges ~= layers.moss or not layers.moss then
    for at, overlay in pairs(kept.moss) do
      if board.mossEdge(layers, game, at, grid.landscape) ~= overlay then
        cells = cells or {}
        cells[at] = true
      end
    end
    layers.moss = layers.moss or {}
    kept.edges = layers.moss
  end
  if not cells then return true end
  for at in pairs(cells) do
    if not replaceCell(kept, sheet, game, grid, layers, at) then return false end
  end
  kept.upperReady = false
  return true, true
end

local function drawBatches(kept, layer)
  for slot = 2 * layer - 1, 2 * layer do
    for _, batch in pairs(kept.batches[slot]) do
      if batch:getCount() > 0 then love.graphics.draw(batch) end
    end
  end
end

-- All lava cells change together at 1.5 Hz. Keep their sprites above
-- the static floor and below the corners without repainting the terrain.
-- The next look is collected a few cells per frame, ready when its turn comes.
local lavaBatch = { [0] = "lava0", "lava1", "lava2", "lava3" }

local function collectLava(kept, sheet, grid, layers, phase, count)
  local cells, first = kept.alone[1], kept.lavaNext[phase] or 1
  if first > #cells then return end
  local last = math.min(#cells, first + count - 1)
  local slot, suffix = lavaBatch[phase], lavaSuffix[phase]
  if first == 1 then
    for _, batch in pairs(kept.batches[slot]) do batch:clear() end
  end
  for index = first, last do
    local at = cells[index]
    local x, y = cellCorner(grid, at)
    addSprite(kept, slot, sheet, layers.lava[at] .. suffix, grid.landscape, x, y, grid.cell)
  end
  kept.lavaNext[phase] = last + 1
end

local function drawLava(kept, sheet, grid, layers)
  local phase = layers.lavaPhase
  -- A new board's next lava picture can be due at once. Later ones have time.
  local ahead = kept.lavaNext[phase] and 8 or rules.SHOVEY_CELLS
  collectLava(kept, sheet, grid, layers, phase, rules.SHOVEY_CELLS)
  collectLava(kept, sheet, grid, layers, (phase + 1) % 4, ahead)
  for _, batch in pairs(kept.batches[lavaBatch[phase]]) do
    if batch:getCount() > 0 then love.graphics.draw(batch) end
  end
end

-- Canvas quads address physical texels. The renderer divides their extent by
-- the texture density when drawing them at logical board coordinates.
function board.canvasRegion(image, x, y, width, height)
  local dpi = image:getDPIScale()
  return love.graphics.newQuad(x * dpi, y * dpi, width * dpi, height * dpi, image)
end

-- Include fixed target markings and closed houses in the terrain. Stop at
-- the first moving layer so a glow or animated floor keeps its draw order.
local function paintTerrain(kept, sheet, game, grid, dpi, target, dynamic, backdrop)
  local width, height
  local ahead = kept.upperReady == kept.layers
  if backdrop then
    -- The frame is already viewport-sized. Paint the opaque board in place
    -- instead of allocating another full canvas and copying the board back.
    kept.terrain = backdrop.image
    width, height = backdrop.width, backdrop.height
  else
    -- Match the viewport so atlas sampling rounds to the same source pixels.
    if target then
      local w, h = target:getPixelDimensions()
      width, height = math.floor(w / dpi + 0.5), math.floor(h / dpi + 0.5)
    else width, height = love.graphics.getDimensions() end
    if kept.backdrop or kept.width ~= width or kept.height ~= height or kept.dpi ~= dpi then
      kept.terrain = love.graphics.newCanvas(width, height, { dpiscale = dpi })
      kept.terrain:setFilter("nearest", "nearest")
    end
  end
  kept.width, kept.height, kept.dpi, kept.backdrop = width, height, dpi, backdrop
  if not ahead or kept.upperWidth ~= width or kept.upperHeight ~= height or kept.upperDpi ~= dpi then kept.upperReady = false end
  local w, h = grid.columns * grid.cell, grid.rows * grid.cell
  kept.region = nil
  kept.terrain:renderTo(function()
    if backdrop then
      love.graphics.setColor(2 / 255, 4 / 255, 5 / 255, 1)
      love.graphics.rectangle("fill", grid.x, grid.y, w, h)
      love.graphics.setColor(1, 1, 1, 1)
    else love.graphics.clear(2 / 255, 4 / 255, 5 / 255, 1) end
    for layer = 1, 3 do
      drawBatches(kept, layer)
      if layer == dynamic then break end
      for _, at in ipairs(kept.alone[layer]) do
        drawCell(sheet, game, grid, kept.layers, layer, at)
      end
    end
  end)
  kept.painted = dynamic
end

-- The terrain's own pixel grid keeps the edges of the markings where they were.
local function paintUpper(kept, sheet, game, grid, width, height, dpi)
  kept.upperReady, kept.upperRegion = true, nil
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for layer = 2, 3 do
    for at = 0, rules.SHOVEY_CELLS - 1 do
      if kept.layers[layer][at] then
        local x, y = cellCorner(grid, at)
        left, top, right, bottom = math.min(left, x), math.min(top, y), math.max(right, x), math.max(bottom, y)
      end
    end
  end
  if not kept.upper or kept.upperWidth ~= width or kept.upperHeight ~= height or kept.upperDpi ~= dpi then
    kept.upper = love.graphics.newCanvas(width, height, { dpiscale = dpi })
    kept.upper:setFilter("nearest", "nearest")
    kept.upperWidth, kept.upperHeight, kept.upperDpi = width, height, dpi
  end
  if right < left then return end
  kept.upper:renderTo(function()
    love.graphics.clear(0, 0, 0, 0)
    for layer = 2, 3 do
      drawBatches(kept, layer)
      for _, at in ipairs(kept.alone[layer]) do drawCell(sheet, game, grid, kept.layers, layer, at) end
    end
  end)
  kept.upperX, kept.upperY = left, top
  kept.upperRegion = board.canvasRegion(kept.upper, left, top, right - left + grid.cell, bottom - top + grid.cell)
end

local function newKept()
  local kept = { id = {}, batches = { {}, {}, {}, {}, {}, {}, {} }, lavaNext = {} }
  for phase = 0, 3 do kept.batches[lavaBatch[phase]] = {} end
  return kept
end

local function keptOf(sheet)
  sheet.kept = sheet.kept or newKept()
  return sheet.kept
end

-- Most objects stand still, so they share one batch as well. Only those that
-- changed since the last picture move in it. Fish and gliding animals are drawn alone.
local function placeObject(kept, sheet, game, grid, layers, at, glides)
  local name, entry = layers[4][at], kept.objects[at]
  local alone = name and (cycles[name] or (glides and glides[at])) and true or false
  local shade = name == "tile-9" and not alone and game.tiles[at] == 102
  if entry and entry.alone == alone and entry.shade == shade and (alone or entry.name == name) then return end
  if entry then
    if entry.alone then kept.moving.stale = true end
    if entry.shade then kept.shaded.stale = true end
    if entry.batch then
      entry.batch:set(entry.id, 0, 0, 0, 0, 0)
      kept.unused[entry.batch] = kept.unused[entry.batch] or {}
      table.insert(kept.unused[entry.batch], entry.id)
    end
    kept.objects[at] = nil
  end
  if not name then return end
  entry = { name = name, alone = alone, shade = shade }
  kept.objects[at] = entry
  if alone then kept.moving.stale = true else
    if shade then kept.shaded.stale = true end
    local x, y = cellCorner(grid, at)
    entry.batch, entry.id = addSprite(kept, 7, sheet, name, grid.landscape, x, y, grid.cell)
  end
end

local function listObjects(kept, field)
  local list = {}
  for at, entry in pairs(kept.objects) do if entry[field] then list[#list + 1] = at end end
  table.sort(list)
  return list
end

-- Places up to COUNT more objects of a new board. Answers whether all have a place.
local function firstObjects(kept, sheet, game, grid, layers, count)
  local cells, first = layers.objectCells, kept.objectNext
  if not first then return true end
  local last = math.min(#cells, first + count - 1)
  for index = first, last do placeObject(kept, sheet, game, grid, layers, cells[index]) end
  kept.objectNext = last + 1
  if last < #cells then return false end
  kept.objectNext, layers.movedObjects = nil, nil
  return true
end

local function placeObjects(kept, sheet, game, grid, layers, glides)
  if kept.objectNext then firstObjects(kept, sheet, game, grid, layers, rules.SHOVEY_CELLS) end
  if layers.movedObjects then
    for at in pairs(layers.movedObjects) do placeObject(kept, sheet, game, grid, layers, at, glides) end
    layers.movedObjects = nil
  end
  if glides and next(glides) == nil then glides = nil end
  if glides or kept.gliding then
    for at in pairs(kept.gliding or {}) do
      if not (glides and glides[at]) then placeObject(kept, sheet, game, grid, layers, at) end
    end
    kept.gliding = nil
    for at in pairs(glides or {}) do
      placeObject(kept, sheet, game, grid, layers, at, glides)
      kept.gliding = kept.gliding or {}
      kept.gliding[at] = true
    end
  end
  if kept.moving.stale then kept.moving = listObjects(kept, "alone") end
  if kept.shaded.stale then kept.shaded = listObjects(kept, "shade") end
end

-- Gets the first picture of a board ready before it is shown, two cells at a
-- time. Answers its layers once drawing only needs to paint them. HIDDEN tells
-- that no other board is on show, whose kept picture this one takes over. With
-- the SCREEN's size it also paints what lies above lava and collects the lava.
function board.prepare(sheet, state, game, grid, walls, now, hidden, screen)
  local layers = state.layers
  if not layers then
    state.layers, state.at = startLayers(game, grid.landscape, walls), 0
  elseif state.at < rules.SHOVEY_CELLS then
    fillLayers(layers, game, now, grid.landscape, walls, state.at, state.at + 1)
    state.at = state.at + 2
    if state.at == rules.SHOVEY_CELLS then
      if layers.lava then layers.lavaPhase = math.floor(now * 1.5) % 4 end
      layers.tick, layers.changes = math.floor(now * 10), 0
    end
  elseif hidden then
    local kept = keptOf(sheet)
    if kept.layers ~= layers then
      startCollect(kept, grid, layers)
      state.layer, state.cell = 1, 0
    end
    if state.layer <= 3 then
      collectPart(kept, sheet, game, grid, state)
      return
    end
    kept.edges = layers.moss
    if not firstObjects(kept, sheet, game, grid, layers, 2) then return end
    if screen and layers.lava and kept.batchLava and not kept.upperMoves then
      for phase = 0, 3 do
        if (kept.lavaNext[phase] or 1) <= #kept.alone[1] then
          collectLava(kept, sheet, grid, layers, phase, 4)
          return
        end
      end
      paintUpper(kept, sheet, game, grid, screen.width, screen.height, screen.dpi)
      kept.upperReady = layers
    end
    kept.prepared = layers
    return layers
  end
end

-- Paints the ground of a prepared board into BACKDROP, so that its first picture
-- only adds the pieces.
function board.paintGround(sheet, game, grid, layers, backdrop)
  local kept = keptOf(sheet)
  if kept.prepared ~= layers and backdrop.terrainOwner == kept.id or not current(kept, sheet, game, grid, layers) then return end
  kept.prepared = nil
  paintTerrain(kept, sheet, game, grid, backdrop.dpi, nil, kept.movingLayer, backdrop)
  backdrop.terrainOwner = kept.id
end

local function drawObjects(kept, sheet, game, grid, layers, time, glides, ready)
  if ready then
    for _, at in ipairs(kept.homes) do drawHome(sheet, grid, at, time) end
  end
  placeObjects(kept, sheet, game, grid, layers, glides)
  for _, at in ipairs(kept.shaded) do
    local x, y = cellCorner(grid, at)
    crateShade(x, y, grid.cell)
  end
  for _, batch in pairs(kept.batches[7]) do
    if batch:getCount() > 0 then love.graphics.draw(batch) end
  end
  for _, at in ipairs(kept.moving) do drawCell(sheet, game, grid, layers, 4, at, time, glides) end
end

local function drawKept(sheet, game, grid, layers, time, glides, ready, backdrop)
  local kept = keptOf(sheet)
  local target, dpi
  if backdrop then
    dpi = backdrop.dpi
  else
    target = love.graphics.getCanvas()
    dpi = target and target:getDPIScale() or love.graphics.getDPIScale()
  end
  local fits, replaced
  local prepared = kept.prepared == layers
  kept.prepared = nil
  if prepared or kept.dpi == dpi then fits, replaced = current(kept, sheet, game, grid, layers) end
  if not fits then collect(kept, sheet, game, grid, layers) end
  local rebuild = not fits or replaced or prepared
  local dynamic = kept.movingLayer
  -- A toolbar repaint can overwrite the shared pixels.
  local frame = kept.backdrop
  if rebuild or kept.painted ~= dynamic or (backdrop and backdrop ~= frame) or
      (frame and frame.terrainOwner ~= kept.id) then
    paintTerrain(kept, sheet, game, grid, dpi, target, dynamic, backdrop)
    if backdrop then backdrop.terrainOwner = kept.id end
  end
  if backdrop then
    love.graphics.draw(backdrop.image, 0, 0)
  else
    if not kept.region then
      kept.region = board.canvasRegion(kept.terrain, grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell)
    end
    love.graphics.draw(kept.terrain, kept.region, grid.x, grid.y)
  end
  -- Only the lava moves here: everything above it up to the objects is one picture.
  if kept.painted == 1 and kept.batchLava and not kept.upperMoves then
    if not kept.upperReady then paintUpper(kept, sheet, game, grid, kept.width, kept.height, dpi) end
    drawLava(kept, sheet, grid, layers)
    if kept.upperRegion then
      love.graphics.setBlendMode("alpha", "premultiplied")
      love.graphics.draw(kept.upper, kept.upperRegion, kept.upperX, kept.upperY)
      love.graphics.setBlendMode("alpha")
    end
    drawObjects(kept, sheet, game, grid, layers, time, glides, ready)
    return
  end
  for layer = kept.painted, 3 do
    if layer > kept.painted then drawBatches(kept, layer) end
    if layer == 1 and kept.batchLava then
      drawLava(kept, sheet, grid, layers)
    else
      for _, at in ipairs(kept.alone[layer]) do
        drawCell(sheet, game, grid, layers, layer, at, time)
      end
    end
  end
  drawObjects(kept, sheet, game, grid, layers, time, glides, ready)
end

-- Both boards are drawn directly during a slide. Keep the upper layers in
-- cell order, looking up the current sprite each frame for animated cells.
local function crossingCells(layers)
  if not layers.crossing then
    local cells = { [4] = layers.objectCells }
    for layer = 2, 3 do
      local order, sprites = {}, layers[layer]
      for at = 0, rules.SHOVEY_CELLS - 1 do
        if sprites[at] then order[#order + 1] = at end
      end
      cells[layer] = order
    end
    layers.crossing = cells
  end
  return layers.crossing
end

-- Secret passages cross the logical left or right edge. In landscape the
-- logical columns run from bottom to top. Keep a border column around the scissor.
local function crossingColumns(grid)
  local cell, width = grid.cell, rules.SHOVEY_WIDTH
  local left, right = -grid.x, grid.width - grid.x
  if grid.landscape then
    local bottom = grid.y + width * cell
    left, right = bottom - grid.height, bottom - 52
  end
  return math.max(0, math.floor((left - grid.slideOffset - cell) / cell)),
    math.min(width - 1, math.floor((right - grid.slideOffset + cell) / cell))
end

-- During a crossing the dense floor runs along a row in portrait and
-- up a column in landscape. Step through it without dividing each cell
-- index. Keep special markings and moss in the ordinary drawing path.
local function crossingFloor(sheet, game, grid, layers, first, last, time)
  local cell, wide, width = grid.cell, grid.landscape, rules.SHOVEY_WIDTH
  local dx, dy = wide and 0 or cell, wide and -cell or 0
  local floors, tiles = layers[1], game.tiles
  for row = 0, rules.SHOVEY_CELLS - 1, width do
    local x, y = cellCorner(grid, row + first)
    for at = row + first, row + last do
      local name = floors[at]
      if tiles[at] == 63 or drawnAlone[name] then
        drawCell(sheet, game, grid, layers, 1, at, time)
      elseif name then
        atlas.draw(sheet, name, wide, x, y, cell, cell)
      end
      x, y = x + dx, y + dy
    end
  end
end

local function drawActors(sheet, game, grid, layers, skin, player, time, sail, pose)
  local cell = grid.cell
  if #layers.boats > 0 then drawBoats(sheet, game, grid, layers, player, skin, time or 0, sail) end
  if player and game.player >= 0 and not (sail and game.ground[game.player] == rules.SHOVEY_BOAT) then
    local sprite = playerSprite(layers, game, grid.landscape, skin)
    local x, y = cellCorner(grid, pose and pose.at or game.player)
    if not pose then
      atlas.draw(sheet, sprite, grid.landscape, x, y, cell, cell)
    elseif pose.width >= 0.015 and pose.height >= 0.015 then
      local w, h = cell * pose.width, cell * pose.height
      love.graphics.push()
      love.graphics.translate(x + cell * (0.5 + (pose.dx or 0)), y + cell * (0.5 + (pose.dy or 0)))
      love.graphics.rotate(pose.angle or 0)
      if pose.charred then love.graphics.setColor(58 / 255, 58 / 255, 64 / 255, 1) end
      atlas.draw(sheet, sprite, grid.landscape, -w / 2, -h / 2, w, h)
      love.graphics.pop()
      love.graphics.setColor(1, 1, 1, 1)
    end
  end
end

-- Paints a board that stays still into a picture with an open sea, one part per
-- call. Answers the picture once it is done. ACTORS adds its boats and Shovey.
-- KEPT holds the sprites and can serve one picture after another.
function board.still(sheet, state, game, grid, walls, kept, actors)
  local layers = state.layers
  if not layers or state.at < rules.SHOVEY_CELLS then
    board.prepare(sheet, state, game, grid, walls, 0)
    return
  end
  if not state.layer then
    kept.openSea = true
    startCollect(kept, grid, layers)
    state.layer, state.cell = 1, 0
  elseif state.layer <= 3 then
    collectPart(kept, sheet, game, grid, state)
  elseif state.layer == 4 then
    if kept.batchLava and (kept.lavaNext[layers.lavaPhase] or 1) <= #kept.alone[1] then
      collectLava(kept, sheet, grid, layers, layers.lavaPhase, 4)
      return
    end
    if firstObjects(kept, sheet, game, grid, layers, 4) then state.layer = 5 end
  else
    local image = love.graphics.newCanvas(grid.columns * grid.cell, grid.rows * grid.cell)
    image:setFilter("linear", "linear")
    image:renderTo(function()
      love.graphics.clear(0, 0, 0, 0)
      love.graphics.setColor(1, 1, 1, 1)
      for layer = 1, 3 do
        drawBatches(kept, layer)
        if layer == 1 and kept.batchLava then
          for _, batch in pairs(kept.batches[lavaBatch[layers.lavaPhase]]) do love.graphics.draw(batch) end
        else
          for _, at in ipairs(kept.alone[layer]) do drawCell(sheet, game, grid, layers, layer, at, 0) end
        end
      end
      drawObjects(kept, sheet, game, grid, layers, 0)
      if actors then drawActors(sheet, game, grid, layers, 0, true) end
    end)
    return image
  end
end

board.newKept = newKept

-- Only what moves while the boat sails: the boat and Shovey.
function board.drawSailing(sheet, game, grid, layers, skin, time, sail)
  love.graphics.setColor(1, 1, 1, 1)
  drawActors(sheet, game, grid, layers, skin, true, time, sail)
end

function board.draw(sheet, game, grid, layers, skin, player, time, sail, pose, glides, ready, backdrop)
  local cell = grid.cell
  if cell <= 0 then
    return
  end
  -- Sample both islands directly under the slide transform and scissor.
  local retain = layers.changes and grid.snap and cell >= 1 and not grid.crossing and love.graphics.newCanvas
  if backdrop and not retain then
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(backdrop.image, 0, 0)
  end
  if not retain and (grid.snap or time == nil) then
    love.graphics.setColor(2 / 255, 4 / 255, 5 / 255, 1)
    love.graphics.rectangle("fill", grid.x, grid.y, grid.columns * cell, grid.rows * cell)
  end
  love.graphics.setColor(1, 1, 1, 1)
  if retain then
    drawKept(sheet, game, grid, layers, time, glides, ready, backdrop)
  else
    local cells = grid.crossing and crossingCells(layers)
    local first, last
    if cells and grid.slideOffset and not glides and not ready then first, last = crossingColumns(grid) end
    for layer = 1, #layers do
      if ready and layer == 4 then
        for at = 0, rules.SHOVEY_CELLS - 1 do
          for under = 1, 3 do
            if layers[under][at] == "tile-7" then drawHome(sheet, grid, at, time) end
          end
        end
      end
      local order = cells and cells[layer]
      if order then
        for _, at in ipairs(order) do
          local column = first and at % rules.SHOVEY_WIDTH
          if not first or (column >= first and column <= last) then
            drawCell(sheet, game, grid, layers, layer, at, time, glides)
          end
        end
      elseif first and layer == 1 and grid.snap then
        crossingFloor(sheet, game, grid, layers, first, last, time)
      else
        for at = 0, rules.SHOVEY_CELLS - 1 do
          drawCell(sheet, game, grid, layers, layer, at, time, glides)
        end
      end
    end
  end
  drawActors(sheet, game, grid, layers, skin, player, time, sail, pose)
end

return board
