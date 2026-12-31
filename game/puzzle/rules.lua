-- Pure Shovey Classic rules. Cell indices and piece IDs match the legacy boards.
local rules = {}

-- Each game gets its own copies. Only occupied cells need further writes.
local emptyCells, unlitCells = {}, {}

local function resetActors(game)
  game.shadow, game.shooters = nil, ""
  game.noShadow, game.noShooters = true, true
  game.noBlocks, game.noAnimals, game.noCrackedWalls = true, true, true
end

local function ResetGame(game, level)
  resetActors(game)
  game.level = level
  game.player = -1
  game.direction = 1
  game.finale_level = -1
  game.powers = 0
  game.keys = 0
  game.moves = 0
  game.teleports = 0
  game.won = false
  game.lost = false
  game.tiles = {}
  game.decorations = rules.ShoveyCopyCells(emptyCells)
  game.ground = {}
  game.objects = rules.ShoveyCopyCells(emptyCells)
  game.light_from = rules.ShoveyCopyCells(unlitCells)
end

function rules.ShoveyCopyCells(value)
  -- The layers start at cell 0. A web build copies the rest much faster in one piece.
  local layer = { unpack(value, 1, rules.SHOVEY_CELLS - 1) }
  layer[0] = value[0]
  return layer
end

function rules.ShoveyCopy(game)
  local copy = {}
  for key, value in pairs(game) do
    if type(value) == "table" then
      copy[key] = rules.ShoveyCopyCells(value)
    else
      copy[key] = value
    end
  end
  return copy
end

-- Player position and counters live outside the five board layers.
function rules.ShoveySameCells(a, b)
  local ag, bg, ao, bo = a.ground, b.ground, a.objects, b.objects
  local atiles, btiles, ad, bd = a.tiles, b.tiles, a.decorations, b.decorations
  local al, bl = a.light_from, b.light_from
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if ag[at] ~= bg[at] or ao[at] ~= bo[at] or atiles[at] ~= btiles[at] or
      ad[at] ~= bd[at] or al[at] ~= bl[at] then return false end
  end
  return true
end

-- Pure Shovey Classic rules, independent of campaigns, graphics and storage.
rules.SHOVEY_WIDTH = 12
rules.SHOVEY_HEIGHT = 20
rules.SHOVEY_CELLS = 240
rules.SHOVEY_TRAIL = 1
rules.SHOVEY_REVERSE = 2
rules.SHOVEY_CHARGED = 4
rules.SHOVEY_AMMO = 8
rules.SHOVEY_SLIDE = 16

local boardWidth, boardCells = rules.SHOVEY_WIDTH, rules.SHOVEY_CELLS

-- All boards share the initial layer values and the same edges.
local left, up, right, down = {}, {}, {}, {}
for at = 0, boardCells - 1 do
  emptyCells[at], unlitCells[at] = 0, 4
  local column = at % boardWidth
  left[at] = column > 0 and at - 1 or -1
  up[at] = at >= boardWidth and at - boardWidth or -1
  right[at] = column < boardWidth - 1 and at + 1 or -1
  down[at] = at < boardCells - boardWidth and at + boardWidth or -1
end

function rules.ShoveyNeighbor(position, direction)
  if direction == 0 then return left[position] or -1 end
  if direction == 1 then return up[position] or -1 end
  if direction == 2 then return right[position] or -1 end
  if direction == 3 then return down[position] or -1 end
  return -1
end

function rules.ShoveyBallColor(kind)
  if kind >= 1 and kind <= 3 then
    return kind
  end
  if kind >= 44 and kind <= 46 then
    return kind - 40
  end
  return -1
end

function rules.ShoveyPitColor(kind)
  if kind >= 4 and kind <= 6 then
    return kind - 3
  end
  if kind >= 47 and kind <= 49 then
    return kind - 43
  end
  return -1
end

function rules.ShoveyPaintColor(kind)
  if kind >= 15 and kind <= 17 then
    return kind - 14
  end
  if kind >= 50 and kind <= 52 then
    return kind - 46
  end
  return -1
end

function rules.ShoveyBallForColor(color)
  if color >= 1 and color <= 3 then
    return color
  end
  if color >= 4 and color <= 6 then
    return color + 40
  end
  return -1
end

function rules.ShoveyColorBlock(kind)
  return (kind >= 36 and kind <= 38) or (kind >= 53 and kind <= 55)
end

-- A colour goal is done while its block shows the first colour of its set.
function rules.ShoveyColorRest(kind)
  return kind == 36 or kind == 53
end

-- The block a colour goal takes: each colour has its own goal, and the red
-- goal (39) also keeps taking the cyan block. -1 for any other kind.
function rules.ShoveyGoalBlock(kind)
  if kind == 39 then
    return 36
  end
  if kind == rules.SHOVEY_BLUE_GOAL then
    return 37
  end
  if kind == rules.SHOVEY_BLUE_GOAL + 1 then
    return 38
  end
  if kind == rules.SHOVEY_BLUE_GOAL + 2 then
    return 53
  end
  if kind == rules.SHOVEY_BLUE_GOAL + 3 then
    return 54
  end
  if kind == rules.SHOVEY_GREEN_GOAL then
    return 55
  end
  return -1
end

function rules.ShoveyColorGoal(kind)
  return rules.ShoveyGoalBlock(kind) >= 0
end

function rules.ShoveyGoalDone(ground, object)
  if ground == 39 then
    return rules.ShoveyColorRest(object)
  end
  return object == rules.ShoveyGoalBlock(ground)
end

-- A kind a board cell may start with.
function rules.ShoveyCellKind(kind)
  return (kind >= 0 and kind <= rules.SHOVEY_LAST_BUTTON) or rules.ShoveyColorGoal(kind) or kind == rules.SHOVEY_BOAT or kind == rules.SHOVEY_BARREL or
  kind == rules.SHOVEY_FLOATING_CRATE or rules.ShoveyMirror(kind) or rules.ShoveyLaserEmitter(kind) or kind == rules.SHOVEY_LASER_RECEIVER or kind == rules.SHOVEY_BEES or kind == rules.SHOVEY_HIVE or rules.ShoveyShooter(kind)
end

-- Where a level ends: the house, or the boat.
function rules.ShoveyHome(kind)
  return kind == 7 or kind == rules.SHOVEY_BOAT
end

-- Decorations that change nothing about play, and the solid ones that act as
-- walls. Cracked wall (62) is the one wall a bomb crate (72) can break.
function rules.ShoveyMaterialFloor(kind)
  return kind >= 99 and kind <= 103
end

function rules.ShoveyDecorFloor(kind)
  return (kind >= 57 and kind <= 61) or rules.ShoveyMaterialFloor(kind)
end

function rules.ShoveyBlockingDecoration(kind)
  return kind == rules.SHOVEY_TREE or kind == rules.SHOVEY_LANTERN or kind == rules.SHOVEY_BOULDER or (kind >= rules.SHOVEY_BUSH and kind <= rules.SHOVEY_STUMP and kind ~= rules.SHOVEY_BARREL) or
  (kind >= rules.SHOVEY_PINE and kind <= rules.SHOVEY_MOSSY_BOULDER) or kind == rules.SHOVEY_CRYSTALS
end

function rules.ShoveySolidDecor(kind)
  return (kind >= 62 and kind <= 64) or kind == 76 or rules.ShoveyBlockingDecoration(kind) or (kind >= 95 and kind <= 98) or kind == rules.SHOVEY_CAVE_WALL
end
rules.SHOVEY_CRACKED_WALL = 62
rules.SHOVEY_PIT = 65
rules.SHOVEY_ICE = 70
rules.SHOVEY_CRACKED_FLOOR = 71
rules.SHOVEY_BOMB = 72
rules.SHOVEY_DUCK = 82
rules.SHOVEY_CHICKEN = rules.SHOVEY_DUCK -- Existing boards keep their stored kind.
rules.SHOVEY_DOG = rules.SHOVEY_CHICKEN -- Existing boards keep their stored kind.
rules.SHOVEY_TURTLE = 83
rules.SHOVEY_TREE = 84
rules.SHOVEY_CRAB = 88
rules.SHOVEY_FISH = 89
rules.SHOVEY_GATE = 92
rules.SHOVEY_LEVER = 93
rules.SHOVEY_LEVER_ON = 94
rules.SHOVEY_DOOR = 104
rules.SHOVEY_DOOR_OPEN = 105
rules.SHOVEY_LANTERN = 106
rules.SHOVEY_BOULDER = 122
rules.SHOVEY_OPEN_GATE = 123
rules.SHOVEY_MOSS_WALL = 127
rules.SHOVEY_MOSS_BUTTON = 131
rules.SHOVEY_LAST_BUTTON = 134
-- Colour block goals besides the red one (39): blue, yellow, cyan, purple
-- and green. A board cell holds a kind up to SHOVEY_LAST_BUTTON or one of these.
rules.SHOVEY_BLUE_GOAL = 143
rules.SHOVEY_GREEN_GOAL = 147
-- A boat at the shore takes Shovey home like the house does
-- a crate pushed
-- into water floats there and can be walked on.
rules.SHOVEY_BOAT = 148
rules.SHOVEY_FLOATING_CRATE = 149
rules.SHOVEY_MIRROR_NE = 150
rules.SHOVEY_MIRROR_NW = 151
rules.SHOVEY_LASER_LEFT = 152
rules.SHOVEY_LASER_UP = 153
rules.SHOVEY_LASER_RIGHT = 154
rules.SHOVEY_LASER_DOWN = 155
rules.SHOVEY_LASER_RECEIVER = 156
rules.SHOVEY_BEES = 167
rules.SHOVEY_HIVE = 168
rules.SHOVEY_SHOOTER_LEFT = 169
rules.SHOVEY_SHOOTER_UP = 170
rules.SHOVEY_SHOOTER_RIGHT = 171
rules.SHOVEY_SHOOTER_DOWN = 172
rules.SHOVEY_LAST_KIND = 172
rules.SHOVEY_SHOOTER_INTERVAL = 3
function rules.ShoveyMirror(kind)
  return kind == rules.SHOVEY_MIRROR_NE or kind == rules.SHOVEY_MIRROR_NW
end

function rules.ShoveyLaserEmitter(kind)
  return kind >= rules.SHOVEY_LASER_LEFT and kind <= rules.SHOVEY_LASER_DOWN
end

function rules.ShoveyShooter(kind)
  return kind >= rules.SHOVEY_SHOOTER_LEFT and kind <= rules.SHOVEY_SHOOTER_DOWN
end

-- Decorations on top of tiles: mushrooms, fallen leaves, bluebells and lily
-- pads are walked over
-- a bush, flower pot and stump block. Barrels push like crates.
rules.SHOVEY_MUSHROOMS = 135
rules.SHOVEY_LILY_PADS = 138
rules.SHOVEY_BUSH = 139
rules.SHOVEY_BARREL = 141
rules.SHOVEY_STUMP = 142
-- Forest decorations: a pine, a fallen log and a mossy boulder block the
-- way and beams
-- ferns are walked over.
rules.SHOVEY_PINE = 158
rules.SHOVEY_MOSSY_BOULDER = 160
rules.SHOVEY_FERN = 161
-- Dark forest ground: a floor like grass, drawn under woods.
rules.SHOVEY_FOREST_FLOOR = 162
-- Caves: a rock floor, a rock wall like the other walls, and crystals that
-- block the way and beams.
rules.SHOVEY_CAVE_FLOOR = 163
rules.SHOVEY_CAVE_WALL = 164
rules.SHOVEY_CRYSTALS = 165
-- Lava: like the abyss, Shovey falls in and nothing can be pushed there.
rules.SHOVEY_LAVA = 166
function rules.ShoveyDrop(kind)
  return kind == rules.SHOVEY_PIT or kind == rules.SHOVEY_LAVA
end

function rules.ShoveyMossColor(kind)
  if kind == 14 then
    return 0
  end
  if kind >= rules.SHOVEY_MOSS_WALL and kind < rules.SHOVEY_MOSS_BUTTON then
    return kind - rules.SHOVEY_MOSS_WALL + 1
  end
  return -1
end

function rules.ShoveyButtonColor(kind)
  if kind == 13 then
    return 0
  end
  if kind >= rules.SHOVEY_MOSS_BUTTON and kind <= rules.SHOVEY_LAST_BUTTON then
    return kind - rules.SHOVEY_MOSS_BUTTON + 1
  end
  return -1
end

function rules.ShoveyMossFloor(kind)
  return (kind == 14) and 0 or 99 + kind - rules.SHOVEY_MOSS_WALL
end

function rules.ShoveyWallFloor(kind)
  if rules.ShoveyMossColor(kind) >= 0 then
    return rules.ShoveyMossFloor(kind)
  end
  if kind >= 95 and kind <= 98 then
    return 99 + kind - 95
  end
  if kind == rules.SHOVEY_CAVE_WALL then
    return rules.SHOVEY_CAVE_FLOOR
  end
  if kind == 12 or kind == 62 or kind == 63 or kind == 76 then
    return 0
  end
  return -1
end

function rules.ShoveyGateStartsOpen(kind)
  return kind >= rules.SHOVEY_OPEN_GATE and kind <= rules.SHOVEY_OPEN_GATE + 3
end

function rules.ShoveyGateColor(kind)
  if kind == rules.SHOVEY_GATE then
    return 0
  end
  if rules.ShoveyGateStartsOpen(kind) then
    return kind - rules.SHOVEY_OPEN_GATE
  end
  if kind >= 107 and kind <= 113 and (kind - 107) % 3 == 0 then
    return 1 + math.floor((kind - 107) / 3)
  end
  return -1
end

function rules.ShoveyLeverColor(kind)
  if kind == rules.SHOVEY_LEVER or kind == rules.SHOVEY_LEVER_ON then
    return 0
  end
  if kind >= 108 and kind <= 115 and (kind - 108) % 3 < 2 then
    return 1 + math.floor((kind - 108) / 3)
  end
  return -1
end

function rules.ShoveyLever(kind)
  return rules.ShoveyLeverColor(kind) >= 0
end

function rules.ShoveyLeverActive(kind)
  return kind == rules.SHOVEY_LEVER_ON or (kind >= 108 and kind <= 115 and (kind - 108) % 3 == 1)
end

function rules.ShoveyClosedDoor(kind)
  return kind == rules.SHOVEY_DOOR or (kind >= 116 and kind <= 120 and kind % 2 == 0)
end

function rules.ShoveyOpenDoor(kind)
  return kind == rules.SHOVEY_DOOR_OPEN or (kind >= 117 and kind <= 121 and kind % 2 == 1)
end

-- Animals span the chicken through the last fish, with gaps for terrain.
local firstAnimal, lastFish = rules.SHOVEY_CHICKEN, 91
function rules.ShoveyFish(kind)
  return kind >= rules.SHOVEY_FISH and kind <= lastFish
end

function rules.ShoveyAnimal(kind)
  return kind == rules.SHOVEY_CHICKEN or kind == rules.SHOVEY_TURTLE or kind == rules.SHOVEY_CRAB or rules.ShoveyFish(kind)
end

-- One-way arrows (66 left, 67 up, 68 right, 69 down): the direction, or -1.
function rules.ShoveyArrow(kind)
  if kind >= 66 and kind <= 69 then
    return kind - 66
  end
  return -1
end

-- Portals of their own colour (cyan 73, purple 74, yellow 75) lead to the
-- other portal of the same colour.
function rules.ShoveyColorPortal(kind)
  return (kind >= 73 and kind <= 75) or (kind >= 85 and kind <= 87)
end

-- The way the mover now entering a cell is going, so a one-way arrow can
-- refuse the other three. -1 means any way: estimates that do not move.
local shovey_enter = -1

-- Barrels retain their picture and otherwise obey every wooden-crate rule.
function rules.ShoveyCrate(kind)
  return kind == 9 or kind == rules.SHOVEY_BARREL
end

function rules.ShoveyMovable(kind)
  return rules.ShoveyBallColor(kind) > 0 or rules.ShoveyCrate(kind) or kind == 19 or kind == 28 or
  rules.ShoveyColorBlock(kind) or kind == 40 or kind == rules.SHOVEY_BOMB or rules.ShoveyMirror(kind) or kind == rules.SHOVEY_HIVE
end

function rules.ShoveyHasIce(game)
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if game.ground[at] == rules.SHOVEY_ICE then
      return true
    end
  end
  return false
end

function rules.ShoveyDigit(byte)
  if byte >= 48 and byte <= 57 then
    return (byte - 48)
  end
  if byte >= 97 and byte <= 102 then
    return (byte - 97) + 10
  end
  return -1
end

-- Boards and checkpoints use exactly two lowercase hex digits per byte.
-- Keep the empty cell in the same byte representation as the board slices.
local emptyByte = string.format("%02x", 0)
local hexBytes = { [emptyByte] = 0 }
for value = 1, 255 do hexBytes[string.format("%02x", value)] = value end

function rules.ShoveyByte(text, at)
  if at < 0 then return -1 end
  return hexBytes[string.sub(text, at + 1, at + 2)] or -1
end

-- Existing boards contain 480 hex digits of pieces. Layered boards append
-- 480 digits of independent floor tiles. Tiles never change puzzle rules.
function rules.ShoveyTerrain(kind)
  return kind == 0 or kind == 12 or rules.ShoveyMossColor(kind) >= 0 or rules.ShoveyPitColor(kind) > 0 or
  kind == 60 or kind == 61 or (kind >= 63 and kind <= 65) or kind == 70 or kind == 76 or kind == 77 or kind == 78 or (kind >= 95 and kind <= 103) or
  (kind >= rules.SHOVEY_FOREST_FLOOR and kind <= rules.SHOVEY_CAVE_WALL) or kind == rules.SHOVEY_LAVA
end

function rules.ShoveyTile(kind)
  return rules.ShoveyTerrain(kind) or (kind >= 57 and kind <= 59) or (kind >= 66 and kind <= 69) or kind == 62 or kind == 71
end

function rules.ShoveyDecoration(kind)
  return kind == 0 or (kind >= 57 and kind <= 59) or (kind >= rules.SHOVEY_MUSHROOMS and kind <= rules.SHOVEY_LILY_PADS) or kind == rules.SHOVEY_FERN or
  rules.ShoveyBlockingDecoration(kind) or kind == rules.SHOVEY_BARREL
end

function rules.ShoveyCosmeticTile(kind)
  return kind == 0 or (kind >= 57 and kind <= 61) or kind == 77 or kind == 78 or rules.ShoveyMaterialFloor(kind) or kind == rules.SHOVEY_FOREST_FLOOR or kind == rules.SHOVEY_CAVE_FLOOR
end

function rules.ShoveyDefaultTile(kind)
  if kind == 62 then
    return 12
  end
  if rules.ShoveyFish(kind) then
    return 64
  end
  if rules.ShoveyTerrain(kind) then
    return kind
  end
  if kind == 7 then
    return 77
  end
  if kind == rules.SHOVEY_BOAT or kind == rules.SHOVEY_FLOATING_CRATE then
    return 64
  end
  return 0
end

-- Moves can relocate or remove a shadow, but cannot create one or spawn a
-- shooter. Only skip scans when the fully decoded board rules them out.
-- Blocks and animals also only move or disappear. Copies retain these flags.
-- Hand-built boards still scan live cells.
local actorGround = {}
for kind = 0, rules.SHOVEY_LAST_KIND do
  actorGround[kind] = kind == 29 or kind == rules.SHOVEY_CRACKED_WALL or
      rules.ShoveyAnimal(kind) or rules.ShoveyShooter(kind)
end

local function recordActors(game, at, kind, object)
  if object == 40 then
    game.shadow = game.shadow == nil and at or false
    game.noShadow = false
  end
  if kind == 29 then game.noBlocks = false
  elseif kind == rules.SHOVEY_CRACKED_WALL then game.noCrackedWalls = false
  elseif rules.ShoveyShooter(kind) then
    -- Fixed shooters fit in one byte per cell. Copies can share the string.
    game.shooters = game.shooters .. string.char(at)
    game.noShooters = false
  elseif rules.ShoveyAnimal(kind) then game.noAnimals = false end
end

-- Restores need a fresh index after applying the saved layers. Initial loads
-- can record the same actors while decoding cells in board order.
function rules.ShoveyCheckActors(game)
  local ground, objects = game.ground, game.objects
  resetActors(game)
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local kind, object = ground[at], objects[at]
    if object == 40 or actorGround[kind] then recordActors(game, at, kind, object) end
  end
end

-- What a cell starts with, from the three kinds a level stores for it: its tile,
-- ground, object and decoration, or false when no board can start so. Levels
-- repeat few of them, so each one is worked out once.
local startCells = {}
local TILE, GROUND, OBJECT, DECORATION, PLAYER = 1, 2, 3, 4, 5
local function startCell(kind, tile, decoration)
  if not rules.ShoveyCellKind(kind) or not rules.ShoveyTile(tile) then return false end
  if rules.ShoveyFish(kind) and tile ~= 64 then return false end
  if decoration >= 79 and decoration <= 81 then decoration = 0 end
  if not rules.ShoveyDecoration(decoration) then return false end
  local terrain = rules.ShoveyCosmeticTile(tile) and 0 or tile
  tile = (tile == 62 and 12) or (tile == 71 and 0) or tile
  local object = 0
  if kind ~= 10 and kind ~= 0 then
    if rules.ShoveyMovable(kind) then
      object = kind
    elseif kind == rules.SHOVEY_CRACKED_FLOOR and (tile == 12 or rules.ShoveySolidDecor(tile)) then
      terrain = rules.SHOVEY_CRACKED_WALL
    else
      terrain = kind
    end
  end
  -- Legacy barrels move out of scenery so they draw only once.
  if decoration == rules.SHOVEY_BARREL then
    if kind ~= 0 then return false end
    object, decoration = rules.SHOVEY_BARREL, 0
  elseif decoration ~= 0 and rules.ShoveyBlockingDecoration(decoration) then
    if kind ~= 0 then return false end
    terrain = decoration
  end
  return { tile, terrain, object, decoration, kind == 10 }
end

-- Return the shared starting cell directly. Unknown bytes invalidate the cell
-- even in the optional layers, where only an absent layer has a default.
local sub = string.sub
local layerSize = boardCells * 2
local function readCell(piece, tileCode, decorationCode)
  local kind = hexBytes[piece]
  if not kind then return end
  local tile
  if tileCode then
    tile = hexBytes[tileCode]
    if not tile then return end
  else
    tile = rules.ShoveyDefaultTile(kind)
  end
  local decoration = hexBytes[decorationCode]
  if not decoration then return end
  local key = kind * 65536 + tile * 256 + decoration
  local cell = startCells[key]
  if cell == nil then
    cell = startCell(kind, tile, decoration)
    startCells[key] = cell
  end
  return cell
end

local function layerCount(data)
  return (#data == layerSize or #data == layerSize * 2 or #data == layerSize * 3) and #data / layerSize
end

local plainCells = {}
local emptyGroup = string.rep(emptyByte, 8)

-- Reads the cells FIRST to LAST of a level into a game that was reset.
local function readCells(game, data, layers, first, last)
  local tiles, decorations = game.tiles, game.decorations
  local ground, objects = game.ground, game.objects
  -- Fill the one-based arrays before adding their separate cell zero.
  local firstCell
  -- Full boards and incremental loads both contain whole eight-cell groups.
  -- A matching run validates every byte in that layer at once.
  for start = first, last, 8 do
    local offset = start * 2
    local noPieces = sub(data, offset + 1, offset + 16) == emptyGroup
    local decor = offset + layerSize * 2
    local noDecor = layers < 3 or sub(data, decor + 1, decor + 16) == emptyGroup
    for position = start, start + 7 do
      local piece = noPieces and emptyByte or sub(data, offset + 1, offset + 2)
      local tileCode = layers > 1 and sub(data, offset + layerSize + 1, offset + layerSize + 2)
      local decorationCode = noDecor and emptyByte or sub(data, decor + 1, decor + 2)
      offset, decor = offset + 2, decor + 2
      local plain = tileCode and piece == emptyByte and decorationCode == emptyByte
      local cell = plain and plainCells[tileCode]
      if not cell then
        cell = readCell(piece, tileCode, decorationCode)
        if not cell then return false end
        if cell[PLAYER] then game.player = position end
        local object = cell[OBJECT]
        -- Stars may touch only after a push. Left and up are already decoded.
        if object == 19 and (objects[rules.ShoveyNeighbor(position, 0)] == 19 or
            objects[rules.ShoveyNeighbor(position, 1)] == 19) then return false end
        if object == 40 or actorGround[cell[GROUND]] then
          recordActors(game, position, cell[GROUND], object)
        elseif plain then
          plainCells[tileCode] = cell
        end
        if object ~= 0 then objects[position] = object end
        local decoration = cell[DECORATION]
        if decoration ~= 0 then decorations[position] = decoration end
      end
      if position == 0 then
        firstCell = cell
      else
        tiles[position], ground[position] = cell[TILE], cell[GROUND]
      end
    end
  end
  if firstCell then tiles[0], ground[0] = firstCell[TILE], firstCell[GROUND] end
  return true
end

local function readLayers(game, level, data)
  local layers = layerCount(data)
  if not layers then return false end
  ResetGame(game, level)
  return readCells(game, data, layers, 0, rules.SHOVEY_CELLS - 1) and game.player >= 0
end

-- The grounds and objects a level starts with and whether it has a pit, without
-- laying out its board. DATA is a level of a loaded campaign.
function rules.ShoveyLevelKinds(data)
  local floors, objects, pit, known = {}, {}, false, {}
  local layers = layerCount(data)
  for position = 0, layers and rules.SHOVEY_CELLS - 1 or -1 do
    local offset = position * 2
    local tile = layers > 1 and sub(data, offset + layerSize + 1, offset + layerSize + 2)
    local decor = offset + layerSize * 2
    local decoration = layers == 3 and sub(data, decor + 1, decor + 2) or emptyByte
    local cell = readCell(sub(data, offset + 1, offset + 2), tile, decoration)
    if cell and not known[cell] then
      known[cell], floors[cell[GROUND]], objects[cell[OBJECT]] = true, true, true
      pit = pit or cell[TILE] == rules.SHOVEY_PIT
    end
  end
  return floors, objects, pit
end

-- Reading the scenery and pieces of an earlier board needs the same
-- validation as play, including the rules for overlapping objects.
function rules.ShoveyReadLayers(data)
  local game = {}
  if readLayers(game, 0, data) then return game end
end

function rules.ShoveyLoadData(game, level, data)
  return readLayers(game, level, data)
end

-- Loads a level like ShoveyLoadData, sixteen cells per call. STATE keeps the
-- place. Answers nothing until it is done.
function rules.ShoveyLoadPart(state, game, level, data)
  local at = state.at
  if not at then
    state.layers, state.at = layerCount(data), 0
    if not state.layers then return false end
    ResetGame(game, level)
  elseif at < rules.SHOVEY_CELLS then
    state.at = math.min(at + 16, rules.SHOVEY_CELLS)
    if not readCells(game, data, state.layers, at, state.at - 1) then return false end
  else
    return game.player >= 0
  end
end

-- A plate can control several walls. Share its state within one read of the
-- board, never across moves (pushes and rule ticks mutate the game in place).
function rules.ShoveyPressedButtons(game)
  local pressed = {}
  local objects, ground = game.objects, game.ground
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if objects[at] ~= 0 then
      local color = rules.ShoveyButtonColor(ground[at])
      if color >= 0 then pressed[color] = true end
    end
  end
  return pressed
end

function rules.ShoveyDoorOpen(game, position, pressed)
  if game.objects[position] ~= 0 then
    return true
  end
  local color = rules.ShoveyMossColor(game.ground[position])
  if color < 0 then
    return false
  end
  if pressed then return pressed[color] == true end
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if game.objects[at] ~= 0 and rules.ShoveyButtonColor(game.ground[at]) == color then
      return true
    end
  end
  return false
end

-- Each colour has one active kind, immediately after its inactive kind.
-- Keep the mapping independent of the board so restored layers need no cache.
local activeLever = {}
for kind = 1, rules.SHOVEY_LAST_KIND do
  if rules.ShoveyLeverActive(kind) then activeLever[rules.ShoveyLeverColor(kind)] = kind end
end

function rules.ShoveyLeversActive(game, color)
  local on, ground = activeLever[color], game.ground
  if not on then return false end
  for at = 0, boardCells - 1 do
    if ground[at] == on then return true end
  end
  return false
end

function rules.ShoveyToggleLevers(game, color)
  local on, ground = activeLever[color], game.ground
  if not on then return end
  local from, to = on - 1, on
  if rules.ShoveyLeversActive(game, color) then from, to = on, on - 1 end
  for at = 0, boardCells - 1 do
    if ground[at] == from then ground[at] = to end
  end
end

function rules.ShoveyGateOpen(game, position)
  if game.objects[position] ~= 0 or game.player == position then
    return true
  end
  local color = rules.ShoveyGateColor(game.ground[position])
  if color < 0 then
    return false
  end
  local starts_open = rules.ShoveyGateStartsOpen(game.ground[position])
  if rules.ShoveyLeversActive(game, color) then
    return not starts_open
  end
  return starts_open
end

-- Classify kinds once. Occupancy and laser paths still depend on the live board.
local objectiveObject, objectiveGround = {}, {}
for kind = 1, rules.SHOVEY_LAST_KIND do
  objectiveObject[kind] = kind == 19 or kind == 28 or kind == 40 or rules.ShoveyBallColor(kind) > 0
  objectiveGround[kind] = kind == 18 or kind == 21 or kind == 29 or kind == 30 or kind == 56 or
    kind == rules.SHOVEY_LASER_RECEIVER or rules.ShoveyColorGoal(kind)
end

local function unfinishedGround(game, at, ground, object)
  if ground == 18 then return not rules.ShoveyCrate(object) end
  if ground == rules.SHOVEY_LASER_RECEIVER then return not rules.ShoveyLaserLit(game, at) end
  return not rules.ShoveyColorGoal(ground) or not rules.ShoveyGoalDone(ground, object)
end

local function countRemaining(game, firstOnly)
  local remaining = 0
  local objects, ground = game.objects, game.ground
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local object, kind = objects[at], ground[at]
    -- Empty cells have no object objective. The first ground objective is the crate goal (18).
    if (object ~= 0 and objectiveObject[object]) or
        (kind >= 18 and objectiveGround[kind] and unfinishedGround(game, at, kind, object)) then
      if firstOnly then return 1, at end
      remaining = remaining + 1
    end
  end
  return remaining
end

function rules.ShoveyRemaining(game)
  return countRemaining(game, false)
end

function rules.ShoveyReady(game, previous)
  -- Recheck the last unfinished cell on the live board, including distant beams.
  if previous then
    local object, kind = game.objects[previous], game.ground[previous]
    if objectiveObject[object] or (objectiveGround[kind] and unfinishedGround(game, previous, kind, object)) then
      return false, previous
    end
  end
  local count, at = countRemaining(game, true)
  return count == 0, at
end

-- A mirror turns a beam: / swaps left with down and up with right, \ swaps
-- left with up and right with down.
function rules.ShoveyLaserReflect(mirror, direction)
  if mirror == rules.SHOVEY_MIRROR_NE then
    return 3 - direction
  end
  return (direction % 2 == 0) and direction + 1 or direction - 1
end

-- A beam crosses floor, water, pits, ice and open gates or doors. Crates
-- and every other piece, walls, trees, closed gates and doors stop it.
function rules.ShoveyBeamStops(game, at)
  local ground = game.ground[at]
  if game.objects[at] ~= 0 then
    return true
  end
  if rules.ShoveyMossColor(ground) >= 0 then
    return not rules.ShoveyDoorOpen(game, at)
  end
  if rules.ShoveyGateColor(ground) >= 0 then
    return not rules.ShoveyGateOpen(game, at)
  end
  return ground == 12 or ground == 62 or ground == 63 or ground == 76 or (ground >= 95 and ground <= 98) or ground == rules.SHOVEY_CAVE_WALL or
  rules.ShoveyBlockingDecoration(ground) or rules.ShoveyClosedDoor(ground) or rules.ShoveyLever(ground) or rules.ShoveyLaserEmitter(ground) or rules.ShoveyShooter(ground) or ground == 34
end

-- The next cell of a beam leaving `at`, and the way it then travels, or -1
-- where the beam ends: past the board, at a receiver or at something solid.
function rules.ShoveyBeamStep(game, at, direction)
  if game.ground[at] == rules.SHOVEY_LASER_RECEIVER then
    return -1, direction
  end
  local next = rules.ShoveyNeighbor(at, direction)
  if next < 0 then
    return -1, direction
  end
  if game.ground[next] == rules.SHOVEY_LASER_RECEIVER then
    return next, direction
  end
  local mirror = game.objects[next]
  if rules.ShoveyMirror(mirror) then
    direction = rules.ShoveyLaserReflect(mirror, direction)
    return next, direction
  end
  if rules.ShoveyBeamStops(game, next) then
    return -1, direction
  end
  return next, direction
end

-- Whether a beam from any emitter reaches the receiver at `receiver`.
function rules.ShoveyLaserLit(game, receiver)
  for source = 0, rules.SHOVEY_CELLS - 1 do
    do
      local emitter = game.ground[source]
      if not rules.ShoveyLaserEmitter(emitter) then
        goto next_emitter
      end
      local direction = emitter - rules.SHOVEY_LASER_LEFT
      local at = source
      for step = 0, rules.SHOVEY_CELLS * 4 do
        at, direction = rules.ShoveyBeamStep(game, at, direction)
        if at < 0 then
          break
        end
        if at == receiver then
          return true
        end
      end
    end
    ::next_emitter::
  end
  return false
end

-- A parked hive calms the neighboring swarm. Moving it away closes the
-- passage again. Only cardinal neighbors count
-- hives never float in water.
function rules.ShoveyBeesCalm(game, position)
  for side = 0, 3 do
    local neighbor = rules.ShoveyNeighbor(position, side)
    if neighbor >= 0 and game.objects[neighbor] == rules.SHOVEY_HIVE then
      return true
    end
  end
  return false
end

-- Each shooter counts moves in light_from[at] (4 on a fresh load counts as 0)
-- and fires along its facing direction on every SHOVEY_SHOOTER_INTERVAL-th move.
function rules.ShoveyShooterPhase(game, at)
  local phase = game.light_from[at]
  return (phase >= 0 and phase < rules.SHOVEY_SHOOTER_INTERVAL) and phase or 0
end

-- Enemy shots cross floor, water, pits, ice and open gates or doors, and stop
-- at pushed pieces, walls, blocking scenery, closed gates or doors, levers,
-- emitters, receivers and other shooters.
function rules.ShoveyEnemyShotStops(game, at)
  local ground = game.ground[at]
  if game.objects[at] ~= 0 then
    return true
  end
  if rules.ShoveyMossColor(ground) >= 0 then
    return not rules.ShoveyDoorOpen(game, at)
  end
  if rules.ShoveyGateColor(ground) >= 0 then
    return not rules.ShoveyGateOpen(game, at)
  end
  return ground == 12 or ground == 62 or ground == 63 or ground == 76 or (ground >= 95 and ground <= 98) or ground == rules.SHOVEY_CAVE_WALL or
  rules.ShoveyBlockingDecoration(ground) or rules.ShoveyClosedDoor(ground) or rules.ShoveyLever(ground) or rules.ShoveyLaserEmitter(ground) or
  ground == rules.SHOVEY_LASER_RECEIVER or rules.ShoveyShooter(ground) or ground == 34
end

function rules.ShoveyShootersStep(game)
  if game.noShooters or game.won or game.lost then
    return
  end
  local shooters = game.shooters
  for index = 1, shooters and #shooters or rules.SHOVEY_CELLS do
    do
      local source = shooters and string.byte(shooters, index) or index - 1
      local kind = game.ground[source]
      if not rules.ShoveyShooter(kind) then
        goto next_shooter
      end
      local phase = rules.ShoveyShooterPhase(game, source) + 1
      if phase < rules.SHOVEY_SHOOTER_INTERVAL then
        game.light_from[source] = phase
        goto next_shooter
      end
      game.light_from[source] = 0
      local direction = kind - rules.SHOVEY_SHOOTER_LEFT
      local at = rules.ShoveyNeighbor(source, direction)
      while at >= 0 and not rules.ShoveyEnemyShotStops(game, at) do
        if at == game.player then
          game.lost = true
          break
        end
        at = rules.ShoveyNeighbor(at, direction)
      end
    end
    ::next_shooter::
  end
end

-- Classify terrain once. Occupancy, powers, direction and the state of
-- buttons, levers and hives are checked on the live board below.
local OPEN, PLAYER_ONLY, MOSS, GATE, ARROW, PIT, PAINT, GOAL = 1, 2, 3, 4, 5, 6, 7, 8
local floorRule, simpleEntry = {}, {}
for kind = 1, rules.SHOVEY_LAST_KIND do
  if rules.ShoveyOpenDoor(kind) or rules.ShoveyButtonColor(kind) >= 0 or kind == 18 or kind == 20 or
      kind == 29 or kind == 30 or kind == 31 or kind == 41 or kind == 42 or kind == 43 or
      rules.ShoveyDecorFloor(kind) or kind == rules.SHOVEY_ICE or kind == rules.SHOVEY_CRACKED_FLOOR or
      kind == rules.SHOVEY_FLOATING_CRATE then
    floorRule[kind] = OPEN
  elseif rules.ShoveyClosedDoor(kind) or rules.ShoveyDrop(kind) or rules.ShoveyColorPortal(kind) or
      kind == 7 or kind == rules.SHOVEY_BOAT or kind == 8 or kind == 11 or kind == 21 or kind == 56 or
      kind == 25 or kind == 27 or kind == 33 or kind == 35 then
    floorRule[kind] = PLAYER_ONLY
  elseif rules.ShoveyMossColor(kind) >= 0 then
    floorRule[kind] = MOSS
  elseif rules.ShoveyGateColor(kind) >= 0 then
    floorRule[kind] = GATE
  elseif rules.ShoveyArrow(kind) >= 0 then
    floorRule[kind] = ARROW
  elseif rules.ShoveyPitColor(kind) > 0 then
    floorRule[kind] = PIT
  elseif rules.ShoveyPaintColor(kind) > 0 then
    floorRule[kind] = PAINT
  elseif rules.ShoveyColorGoal(kind) then
    floorRule[kind] = GOAL
  end
  -- These allow the player unconditionally. Coloured pits, paint and
  -- goals only react to pieces. Sensors and covered pits still need step effects.
  local rule = floorRule[kind]
  simpleEntry[kind] = (rule == OPEN and kind ~= 20 and kind ~= 41 and kind ~= 42) or
    rule == PIT or rule == PAINT or rule == GOAL
end

function rules.ShoveyFloorAllows(game, position, object)
  if position < 0 or position >= rules.SHOVEY_CELLS then return false end
  local kind = game.ground[position]
  if kind == 0 then return true end
  local rule = floorRule[kind]
  if rule == OPEN then return true end
  local player = object == 10
  if rule == PLAYER_ONLY then return player end
  if rule == MOSS then return rules.ShoveyDoorOpen(game, position) end
  if rule == GATE then return rules.ShoveyGateOpen(game, position) end
  if rule == ARROW then return shovey_enter < 0 or shovey_enter == rules.ShoveyArrow(kind) end
  if rule == PIT then return player or rules.ShoveyBallColor(object) == rules.ShoveyPitColor(kind) end
  if rule == PAINT then return player or rules.ShoveyBallColor(object) > 0 end
  if rule == GOAL then return player or rules.ShoveyColorBlock(object) end
  if kind == rules.SHOVEY_BEES then
    return object ~= rules.SHOVEY_HIVE and rules.ShoveyBeesCalm(game, position)
  end
  if kind == 26 then return player and bit.band(game.powers, rules.SHOVEY_AMMO) == 0 end
  return false
end

function rules.ShoveyCanEnter(game, position, object)
  return position >= 0 and position < rules.SHOVEY_CELLS and game.objects[position] == 0 and
  rules.ShoveyFloorAllows(game, position, object)
end

-- A push cycles a colour block, leaves other movable pieces unchanged and
-- cannot move the shadow. Terrain effects still depend on the destination.
local pushedObject = {}
for kind = 1, rules.SHOVEY_LAST_KIND do
  if kind ~= 40 and rules.ShoveyMovable(kind) then
    if rules.ShoveyColorBlock(kind) then
      local last = kind <= 38 and 38 or 55
      pushedObject[kind] = kind == last and last - 2 or kind + 1
    else
      pushedObject[kind] = kind
    end
  end
end

local function push(game, from, direction, object)
  local objects = game.objects
  local pushed = pushedObject[object]
  local to = rules.ShoveyNeighbor(from, direction)
  if not pushed or to < 0 or to == game.player or objects[to] ~= 0 then return false end

  local ground = game.ground[to]
  if ground ~= 0 then
    if ground == rules.SHOVEY_CRACKED_WALL and object == rules.SHOVEY_BOMB then
      objects[from], game.ground[to], game.tiles[to] = 0, 0, 0
      return true
    end
    if ground == 64 and rules.ShoveyCrate(object) then
      objects[from], game.ground[to] = 0, rules.SHOVEY_FLOATING_CRATE
      return true
    end
    shovey_enter = direction
    local allowed = rules.ShoveyFloorAllows(game, to, object)
    shovey_enter = -1
    if not allowed then return false end

    -- FloorAllows admits only matching balls to pits and only balls to paint.
    local rule = floorRule[ground]
    if rule == PIT then
      objects[from] = 0
      return true
    elseif rule == PAINT then
      pushed = rules.ShoveyBallForColor(rules.ShoveyPaintColor(ground))
      game.ground[to] = 0
    elseif ground == 42 then
      game.ground[to] = 23
    end
  end
  objects[from], objects[to] = 0, pushed
  if object == 19 then
    local touching = false
    for side = 0, 3 do
      local neighbor = rules.ShoveyNeighbor(to, side)
      if neighbor >= 0 and objects[neighbor] == 19 then
        touching = true
        objects[neighbor] = 0
      end
    end
    if touching then
      objects[to] = 0
    end
  end
  return true
end

function rules.ShoveyPush(game, from, direction)
  return push(game, from, direction, game.objects[from])
end

-- The shadow mirrors every accepted move, then the game tests whether both
-- actors meet. Walls and failed pushes do not move the shadow, and neither
-- does home: the shadow only crosses plain floor.
function rules.ShoveyShadowAdvance(game, direction)
  if game.noShadow then return end
  local objects, shadow = game.objects, game.shadow
  -- Only a lone shadow keeps its position. With several, the first in
  -- board order can change on each step. Unindexed boards also scan.
  if not shadow then
    for at = 0, rules.SHOVEY_CELLS - 1 do
      if objects[at] == 40 then
        shadow = at
        break
      end
    end
  end
  if not shadow or shadow < 0 or objects[shadow] ~= 40 then return end
  local to = rules.ShoveyNeighbor(shadow, (direction + 2) % 4)
  if to >= 0 and objects[to] == 0 and game.ground[to] == 0 then
    objects[shadow] = 0
    shadow = to
    objects[shadow] = 40
  end
  if shadow == game.player then
    objects[shadow] = 0
    shadow = -1
  end
  if game.shadow then game.shadow = shadow end
end

function rules.ShoveySensor(game, position)
  local ground = game.ground
  local another = false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if at ~= position and ground[at] == 41 then
      another = true
      break
    end
  end
  if not another then
    ground[position] = 41
    return
  end
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if at == position or ground[at] == 41 then
      ground[at] = (game.objects[at] == 0) and 23 or 42
    end
  end
end

-- The view can skip snapshots and cell comparisons when a walk changes
-- only position, direction and move count. Gates can affect distant beams.
function rules.ShoveyPlainWalk(game, direction)
  if direction < 0 or direction > 3 or game.powers ~= 0 or not game.noShadow or not game.noShooters or
      game.won or game.lost or game.level == game.finale_level then return false end
  local from = game.player
  local to = rules.ShoveyNeighbor(from, direction)
  if to < 0 or game.ground[from] ~= 0 or game.objects[to] ~= 0 then return false end
  local kind = game.ground[to]
  if kind ~= 0 and not rules.ShoveyHome(kind) then return false end
  local tiles, decorations = game.tiles, game.decorations
  local clear = floorRule[tiles[from]] ~= GATE and floorRule[tiles[to]] ~= GATE and
    floorRule[decorations[from]] ~= GATE and floorRule[decorations[to]] ~= GATE and
    floorRule[game.objects[from]] ~= GATE
  -- An empty house or boat can also end a walk without changing a cell.
  -- Keep unfinished exits on the ordinary rules path.
  if clear and kind ~= 0 then return false, to, (rules.ShoveyReady(game)) end
  return clear, to
end

-- A blocked step returns false. A successful step either permits another
-- slide step or ends the slide after a push, lever or unpowered plain floor.
local MOVED, STOPPED = 1, 2
-- Inspect the destination once, before a push can change its contents.
local function step(game, direction)
  local from = game.player
  local to = rules.ShoveyNeighbor(from, direction)
  if to < 0 then
    return false
  end
  local ground = game.ground
  local kind = ground[to]
  -- Ice keeps the slide going without slide power, but a push always ends it.
  if (kind == 0 or simpleEntry[kind]) and
      ground[from] ~= rules.SHOVEY_CRACKED_FLOOR and
      (game.powers == 0 or bit.band(game.powers, rules.SHOVEY_TRAIL) == 0) then
    local object = game.objects[to]
    local pushing = object ~= 0 and object ~= 40
    if pushing and not push(game, to, direction, object) then return false end
    -- A shadow may occupy the landing cell. Resolve it before shooters
    -- advance, just as on a step with terrain effects.
    game.player = to
    if not game.noShadow then rules.ShoveyShadowAdvance(game, direction) end
    game.moves = game.moves + 1
    if not game.noShooters then rules.ShoveyShootersStep(game) end
    if pushing or (kind ~= rules.SHOVEY_ICE and game.powers == 0) then return STOPPED end
    return MOVED
  end
  local lever = rules.ShoveyLeverColor(kind)
  if lever >= 0 then
    rules.ShoveyToggleLevers(game, lever)
    game.moves = game.moves + 1
    rules.ShoveyShootersStep(game)
    return STOPPED
  end
  local object = game.objects[to]
  local pushing = object ~= 0 and object ~= 40
  if kind == 34 and game.keys > 0 then
    game.keys = game.keys - 1
    ground[to] = 0
    return pushing and STOPPED or MOVED
  end

  -- Decide floor entry before moving an object: pushing the crate off a
  -- door must allow Shovey to follow it through that previously open door.
  -- Conversely, a solid floor must never move an object as a side effect.
  shovey_enter = direction
  local entered = rules.ShoveyFloorAllows(game, to, 10)
  shovey_enter = -1
  if not entered then
    return false
  end
  if pushing and not push(game, to, direction, object) then
    return false
  end
  if rules.ShoveyClosedDoor(kind) then
    ground[to] = kind + 1
  end
  game.player = to
  rules.ShoveyShadowAdvance(game, direction)
  if kind == 8 or rules.ShoveyColorPortal(kind) then

    -- Teleporting scans columns first and takes the first other free portal
    -- of the same kind.
    local destination = -1
    local objects = game.objects
    for x = 0, boardWidth - 1 do
      for at = x, boardCells - 1, boardWidth do
        if at ~= to and ground[at] == kind and objects[at] == 0 then
          destination = at
          break
        end
      end
      if destination >= 0 then
        break
      end
    end
    if destination >= 0 then
      to = destination
      game.player = to
      rules.ShoveyShadowAdvance(game, direction)
      game.teleports = game.teleports + 1
    end
  end
  game.moves = game.moves + 1
  -- Cracked floor gives way once Shovey has stepped off it.
  if from ~= to and ground[from] == rules.SHOVEY_CRACKED_FLOOR then
    ground[from] = rules.SHOVEY_PIT
  end
  if rules.ShoveyDrop(kind) then
    game.lost = true
  end
  if kind == 11 then
    game.powers = bit.bor(game.powers, rules.SHOVEY_TRAIL)
  end
  if kind == 25 then
    game.powers = bit.bor(game.powers, rules.SHOVEY_REVERSE)
    ground[to] = 0
  end
  if kind == 26 then
    game.powers = bit.bor(game.powers, rules.SHOVEY_AMMO)
    ground[to] = 0
  end
  if kind == 35 then
    game.powers = bit.bor(game.powers, rules.SHOVEY_SLIDE)
    ground[to] = 0
  end
  if kind == 21 or kind == 56 then
    ground[to] = 0
  end
  if kind == 33 then
    game.keys = game.keys + 1
    ground[to] = 0
  end
  if kind == 27 then
    if bit.band(game.powers, rules.SHOVEY_CHARGED) ~= 0 then
      game.lost = true
    else
      game.powers = bit.bor(game.powers, rules.SHOVEY_CHARGED)
    end
  end
  if kind == 20 or kind == 41 then
    rules.ShoveySensor(game, to)
  end
  if kind == 42 then
    ground[to] = 23
  end
  if ground[to] == 0 and bit.band(game.powers, rules.SHOVEY_TRAIL) ~= 0 then
    ground[to] = 11
  end
  if rules.ShoveyHome(kind) and rules.ShoveyReady(game) then
    game.won = true
  end
  rules.ShoveyShootersStep(game)
  return pushing and STOPPED or MOVED
end

function rules.ShoveyStep(game, direction)
  return step(game, direction) ~= false
end

function rules.ShoveyMove(game, direction)
  if direction < 0 or direction > 3 or game.won or game.lost or game.level == game.finale_level then
    return false
  end
  local powers = game.powers
  if powers ~= 0 and bit.band(powers, rules.SHOVEY_REVERSE) ~= 0 then
    direction = (direction + 2) % 4
  end
  game.direction = direction
  local slide = powers ~= 0 and bit.band(powers, rules.SHOVEY_SLIDE) ~= 0
  -- Shovey stops sliding the moment he pushes something: a crate or ball
  -- pushed on the ice moves one cell, then Shovey stands still.
  local changed = step(game, direction)
  if changed == MOVED then
    local visited
    while slide or game.ground[game.player] == rules.SHOVEY_ICE do
      if game.won or game.lost or (visited and visited[game.player]) then break end
      visited = visited or {}
      visited[game.player] = true
      if step(game, direction) ~= MOVED then
        break
      end
    end
  end
  return changed ~= false
end

-- Ground that stays as it is when Shovey enters it or walks into it.
local steadyGround = { [0] = true, [12] = true, [18] = true, [63] = true, [rules.SHOVEY_ICE] = true, [76] = true }
for kind = 1, 255 do
  if rules.ShoveyColorGoal(kind) or rules.ShoveyButtonColor(kind) >= 0 or (kind >= 95 and kind <= 98) then
    steadyGround[kind] = true
  end
end

-- A trail changes the ground behind Shovey, and a reversed step goes the other way.
local groundPowers = rules.SHOVEY_TRAIL + rules.SHOVEY_REVERSE

-- The next step of a slide. Boards that differ only in Shovey share their cells.
local function slideStep(game, direction)
  local to = rules.ShoveyNeighbor(game.player, direction)
  if to < 0 or game.objects[to] ~= 0 or not steadyGround[game.ground[to]] or not game.noShadow or not game.noShooters or
      bit.band(game.powers, rules.SHOVEY_TRAIL) ~= 0 or game.ground[game.player] == rules.SHOVEY_CRACKED_FLOOR then
    return rules.ShoveyCopy(game)
  end
  local shared = {}
  for key, value in pairs(game) do shared[key] = value end
  return shared
end

-- Adds the next board of a slide, or notes that the last one ends it.
function rules.ShoveySlideOn(state)
  local game, direction = state.last, state.direction
  if state.done or game.won or game.lost or state.visited[game.player] or
    (not state.always and game.ground[game.player] ~= rules.SHOVEY_ICE) then
    state.done = true
    return
  end
  state.visited[game.player] = true
  local after = slideStep(game, direction)
  local moved = step(after, direction)
  if not moved then
    state.done = true
    return
  end
  if state.count < state.capacity then state.count = state.count + 1 end
  state.frames[state.count], state.last, state.done = after, after, moved == STOPPED
end

-- The boards a move passes through, for drawing a slide one cell at a time:
-- the same rules as ShoveyMove, recording the game after every step. Returns
-- how many boards were written; the last is the board ShoveyMove leaves. With
-- OWN the first one is START itself, for a caller that no longer needs it.
-- With SLIDE only the first two are written, and ShoveySlideOn adds the others.
function rules.ShoveyMoveFrames(start, direction, frames, capacity, own, slide)
  capacity = capacity or rules.SHOVEY_CELLS + 1
  if capacity < 2 then
    return 0
  end
  local game = start
  if direction < 0 or direction > 3 or game.won or game.lost or game.level == game.finale_level then
    return 0
  end
  if game.powers ~= 0 and bit.band(game.powers, rules.SHOVEY_REVERSE) ~= 0 then
    direction = (direction + 2) % 4
  end
  if not own then game = rules.ShoveyCopy(start) end
  game.direction = direction
  local state = slide or {}
  state.always = game.powers ~= 0 and bit.band(game.powers, rules.SHOVEY_SLIDE) ~= 0
  state.direction, state.count, state.visited = direction, 1, {}
  state.capacity = capacity
  local changed = step(game, direction)
  if not changed then
    return 0
  end
  frames[1], state.frames, state.last, state.done = game, frames, game, changed == STOPPED
  if slide then rules.ShoveySlideOn(state) else
    while not state.done do rules.ShoveySlideOn(state) end
  end
  return state.count
end

-- Whether a shot flying through this cell stops there. A shot pierces
-- targets but stops at solid objects, walls, doors and pickups
-- in
-- particular a star survives it. The view and the solvers ask the same.
function rules.ShoveyShotStops(game, at)
  local ground = game.ground[at]
  local object = game.objects[at]
  if object == 28 then
    return false
  end
  return rules.ShoveyBallColor(object) > 0 or rules.ShoveyCrate(object) or object == 19 or
  rules.ShoveyColorBlock(object) or object == rules.SHOVEY_BOMB or ground == 12 or rules.ShoveySolidDecor(ground) or rules.ShoveyMossColor(ground) >= 0 or
  rules.ShoveyLaserEmitter(ground) or ground == rules.SHOVEY_LASER_RECEIVER or rules.ShoveyShooter(ground) or
  ground == 26 or ground == 33 or ground == 34 or rules.ShoveyGateColor(ground) >= 0 or rules.ShoveyClosedDoor(ground) or rules.ShoveyLever(ground)
end

function rules.ShoveyFire(game)
  if game.won or game.lost or game.level == game.finale_level or bit.band(game.powers, rules.SHOVEY_AMMO) == 0 then
    return false
  end
  game.powers = bit.band(game.powers, bit.bnot(rules.SHOVEY_AMMO))
  local at = rules.ShoveyNeighbor(game.player, game.direction)
  while at >= 0 and not rules.ShoveyShotStops(game, at) do
    if game.objects[at] == 28 then
      game.objects[at] = 0
    end
    at = rules.ShoveyNeighbor(at, game.direction)
  end
  game.moves = game.moves + 1
  rules.ShoveyShootersStep(game)
  return true
end

-- What one move or shot did that is worth hearing. The engine reports no
-- events, so the view keeps the board from before and compares.
rules.SHOVEY_EVENT_NONE = 0
rules.SHOVEY_EVENT_PUSH = 1
rules.SHOVEY_EVENT_PIT = 2
rules.SHOVEY_EVENT_GOAL = 3
rules.SHOVEY_EVENT_PICKUP = 4
rules.SHOVEY_EVENT_DOOR = 5
rules.SHOVEY_EVENT_TELEPORT = 6
rules.SHOVEY_EVENT_SHOT = 7
rules.SHOVEY_EVENT_WON = 8
rules.SHOVEY_EVENT_LOST = 9
-- Equal cells cancel out of the before/after totals, except for receivers,
-- gates and moss walls, which can change state when another cell changes.
local remoteEffect = {}
for kind = 0, 255 do
  if kind == rules.SHOVEY_LASER_RECEIVER or rules.ShoveyMossColor(kind) >= 0 or rules.ShoveyGateColor(kind) >= 0 then
    remoteEffect[kind] = true
  end
end

local function countEventCell(tally, game, at, ground, object)
  local ball = rules.ShoveyBallColor(object) > 0
  if ball then tally.balls = tally.balls + 1 end
  if ground == 21 or ground == 56 then tally.apples = tally.apples + 1 end
  if objectiveObject[object] or (objectiveGround[ground] and unfinishedGround(game, at, ground, object)) then
    tally.remaining = tally.remaining + 1
  end
  if rules.ShoveyMossColor(ground) >= 0 then
    tally.pressed = tally.pressed or rules.ShoveyPressedButtons(game)
    if not rules.ShoveyDoorOpen(game, at, tally.pressed) then tally.closed = tally.closed + 1 end
  elseif ground == 34 or rules.ShoveyClosedDoor(ground) or (rules.ShoveyGateColor(ground) >= 0 and not rules.ShoveyGateOpen(game, at)) then
    tally.closed = tally.closed + 1
  end
end

-- All cells that can react to a change elsewhere.
function rules.ShoveyReacting(game)
  local reacting, ground = {}, game.ground
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if remoteEffect[ground[at]] then reacting[#reacting + 1] = at end
  end
  return reacting
end

-- The only cells a step or push on such ground can change: the one Shovey
-- enters, the one behind it and, when stars meet there, its neighbors. Every
-- other move answers nil. REACTING comes from ShoveyReacting.
function rules.ShoveyPushCells(game, direction, reacting)
  if not reacting or direction < 0 or (game.powers ~= 0 and bit.band(game.powers, groundPowers) ~= 0) or
      not game.noShadow or not game.noShooters or game.ground[game.player] == rules.SHOVEY_CRACKED_FLOOR then return nil end
  local to = rules.ShoveyNeighbor(game.player, direction)
  if to < 0 or not steadyGround[game.ground[to]] then return nil end
  local object = game.objects[to]
  if object == 0 then return { reacting = reacting } end
  local cells = { to, reacting = reacting }
  local behind = rules.ShoveyNeighbor(to, direction)
  if behind >= 0 then
    cells[2] = behind
    -- Only a star can remove objects beside its destination.
    if object ~= 19 then return cells end
    for side = 0, 3 do
      local at = rules.ShoveyNeighbor(behind, side)
      if at >= 0 and at ~= to then cells[#cells + 1] = at end
    end
  end
  return cells
end

local function pushChanges(before, after, push)
  local changes, remote, tiles, terrain = {}, {}, false, false
  for index = 1, #push do
    local at = push[index]
    local tile = before.tiles[at] ~= after.tiles[at]
    local ground = tile or before.ground[at] ~= after.ground[at] or before.light_from[at] ~= after.light_from[at]
    if ground or before.objects[at] ~= after.objects[at] then
      changes[#changes + 1] = at
      changes[-1 - at] = true
    end
    terrain, tiles = terrain or ground, tiles or tile
  end
  for _, at in ipairs(push.reacting) do
    if not changes[-1 - at] then remote[#remote + 1] = at end
  end
  changes.remote, changes.terrain, changes.tiles = remote, terrain, tiles
  -- New ground can react as well: look at the whole board after the next move.
  changes.reacting = not terrain and push.reacting or nil
  return changes
end

-- One look at both boards for everything that follows a move: the changed
-- cells, the unchanged ones that can still react to a change elsewhere, and
-- whether anything besides an object changed.
function rules.ShoveyChanges(before, after, push)
  if push then return pushChanges(before, after, push) end
  local changes, remote, reacting = {}, {}, {}
  local ag, bg, ao, bo = before.ground, after.ground, before.objects, after.objects
  local al, bl = before.light_from, after.light_from
  local atiles, btiles, ad, bd = before.tiles, after.tiles, before.decorations, after.decorations
  local tiles, terrain = false, false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local ground = bg[at]
    local reacts = remoteEffect[ground]
    if ag[at] ~= ground or al[at] ~= bl[at] then
      changes[#changes + 1] = at
      terrain = true
      if atiles[at] ~= btiles[at] or ad[at] ~= bd[at] then tiles = true end
    elseif atiles[at] ~= btiles[at] or ad[at] ~= bd[at] then
      changes[#changes + 1] = at
      terrain, tiles = true, true
    elseif ao[at] ~= bo[at] then
      changes[#changes + 1] = at
    elseif reacts then
      remote[#remote + 1] = at
    end
    if reacts then reacting[#reacting + 1] = at end
  end
  changes.remote, changes.reacting, changes.terrain, changes.tiles = remote, reacting, terrain, tiles
  return changes
end

-- Make an older copy equal again after a move that changed only these cells.
function rules.ShoveyCatchUp(copy, game, changes)
  for key, value in pairs(copy) do
    if type(value) ~= "table" and game[key] == nil then copy[key] = nil end
  end
  for key, value in pairs(game) do
    if type(value) ~= "table" then
      copy[key] = value
    elseif changes then
      local layer = copy[key]
      for index = 1, #changes do
        local at = changes[index]
        layer[at] = value[at]
      end
    end
  end
end

-- The most meaningful event first
-- a plain step is quiet.
function rules.ShoveyEvent(before, after, changes)
  if after.won and not before.won then
    return rules.SHOVEY_EVENT_WON
  end
  if after.lost and not before.lost then
    return rules.SHOVEY_EVENT_LOST
  end

  -- A step that changes no cell is heard only by what Shovey carries, unless
  -- he holds a gate open.
  changes = changes or rules.ShoveyChanges(before, after)
  if #changes == 0 and rules.ShoveyGateColor(before.ground[before.player] or 0) < 0 and
    rules.ShoveyGateColor(after.ground[after.player] or 0) < 0 then
    if after.teleports > before.teleports then return rules.SHOVEY_EVENT_TELEPORT end
    if after.keys > before.keys or bit.band(after.powers, bit.bnot(before.powers)) ~= 0 then return rules.SHOVEY_EVENT_PICKUP end
    if bit.band(before.powers, rules.SHOVEY_AMMO) ~= 0 and bit.band(after.powers, rules.SHOVEY_AMMO) == 0 then
      return rules.SHOVEY_EVENT_SHOT
    end
    return rules.SHOVEY_EVENT_NONE
  end
  local was = { balls = 0, apples = 0, closed = 0, remaining = 0 }
  local now = { balls = 0, apples = 0, closed = 0, remaining = 0 }
  local ag, bg, ao, bo = before.ground, after.ground, before.objects, after.objects
  local pushed = false
  for index = 1, #changes do
    local at = changes[index]
    local old, new, from, to = ag[at], bg[at], ao[at], bo[at]
    if old ~= new or from ~= to or remoteEffect[old] then
      countEventCell(was, before, at, old, from)
      countEventCell(now, after, at, new, to)
      -- The shadow moves by itself with every step.
      if from ~= to and from ~= 40 and to ~= 40 then pushed = true end
    end
  end
  for _, at in ipairs(changes.remote) do
    countEventCell(was, before, at, ag[at], ao[at])
    countEventCell(now, after, at, bg[at], bo[at])
  end
  if now.balls < was.balls then
    return rules.SHOVEY_EVENT_PIT
  end

  -- A crate or colour block on its goal, stars that meet, a target or
  -- the shadow cleared. An eaten apple is a pickup, not a goal.
  if now.remaining + was.apples - now.apples < was.remaining then
    return rules.SHOVEY_EVENT_GOAL
  end
  if now.closed < was.closed then
    return rules.SHOVEY_EVENT_DOOR
  end
  if after.teleports > before.teleports then
    return rules.SHOVEY_EVENT_TELEPORT
  end
  if now.apples < was.apples or after.keys > before.keys or bit.band(after.powers, bit.bnot(before.powers)) ~= 0 then
    return rules.SHOVEY_EVENT_PICKUP
  end
  if pushed then return rules.SHOVEY_EVENT_PUSH end
  if bit.band(before.powers, rules.SHOVEY_AMMO) ~= 0 and bit.band(after.powers, rules.SHOVEY_AMMO) == 0 then
    return rules.SHOVEY_EVENT_SHOT
  end
  local shooters = before.shooters
  for index = 1, shooters and #shooters or rules.SHOVEY_CELLS do
    local at = shooters and string.byte(shooters, index) or index - 1
    if rules.ShoveyShooter(before.ground[at]) and rules.ShoveyShooterPhase(before, at) == rules.SHOVEY_SHOOTER_INTERVAL - 1 and
    rules.ShoveyShooterPhase(after, at) == 0 then
      return rules.SHOVEY_EVENT_SHOT
    end
  end
  return rules.SHOVEY_EVENT_NONE
end

-- Split the multiplier so both products stay exact in a double. The high
-- half times the high half is a multiple of 2^32 and drops out.
local function Multiply32(value, high, low)
  return (value * low + bit.band(value, 65535) * high * 65536) % 4294967296
end

-- Animals wander on clear floor and block both Shovey and pushed pieces.
-- Trees, hazards, objects and the player are never valid destinations.
function rules.ShoveyAnimalMix(value)
  local mixed = Multiply32(bit.bxor(value, bit.rshift(value, 16)), 0x7feb, 0x352d)
  mixed = Multiply32(bit.bxor(mixed, bit.rshift(mixed, 15)), 0x846c, 0xa68b)
  return bit.bxor(mixed, bit.rshift(mixed, 16)) % 4294967296
end

function rules.ShoveyAnimalsTick(game)
  if game.noAnimals or game.won or game.lost then
    return false
  end

  -- Use the animal state already kept by saves, undo and solver searches.
  -- Each animal gets its own choice, including its very first step.
  -- Snapshot in cell order while seeding. Each animal moves once, even
  -- when its destination comes later in the scan.
  local animals, ground = {}, game.ground
  local seed = 0x9e3779b9
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local kind = ground[at]
    if kind >= firstAnimal and kind <= lastFish and rules.ShoveyAnimal(kind) then
      animals[#animals + 1] = at
      seed = rules.ShoveyAnimalMix(bit.bxor(seed, at * 137 + kind * 17 + game.light_from[at]))
    end
  end
  local moved = false
  for index = 1, #animals do
    local at = animals[index]
    local roll = rules.ShoveyAnimalMix(bit.bxor(seed, (at + 1) * 131 + ground[at] * 7))
    if rules.ShoveyAnimalStep(game, at, roll) >= 0 then moved = true end
  end
  return moved
end

function rules.ShoveyTick(game)
  if game.won or game.lost or game.level == game.finale_level then
    return false
  end
  local moved = rules.ShoveyBlocksTick(game)
  return rules.ShoveyAnimalsTick(game) or moved
end

-- Moving blocks advance one cell along their paths.
-- Answers whether a block moved or turned, and the cells each of them changed.
function rules.ShoveyBlocksTick(game)
  if game.noBlocks or game.won or game.lost or game.level == game.finale_level then
    return false
  end
  local ground = game.ground
  local blocks, occupied = {}, {}
  local reserved = {}
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if ground[at] == 29 then
      blocks[#blocks + 1] = at
      occupied[at] = true
    end
  end
  local moved, changed = false, {}
  for index = 1, #blocks do
    do
      local block = blocks[index]
      local cells = { block }
      changed[#changed + 1] = cells
      local direction = game.light_from[block]
      if direction == 4 then
        direction = 2
      end
      local to = rules.ShoveyNeighbor(block, direction)
      if to < 0 or occupied[to] or reserved[to] or game.objects[to] ~= 0 or
      (ground[to] ~= 30 and ground[to] ~= 31) then
        to = -1
      end
      if to < 0 then
        local order = {3, 1, 2, 0}
        if direction == 1 or direction == 3 then
          order = {2, 0, 3, 1}
        end
        for terrain = 30, 31 do
          for _, next in ipairs(order) do
            local neighbor = rules.ShoveyNeighbor(block, next)
            if neighbor >= 0 and not occupied[neighbor] and not reserved[neighbor] and
            game.objects[neighbor] == 0 and ground[neighbor] == terrain then
              game.light_from[block] = next
              break
            end
          end
          if game.light_from[block] ~= 4 and game.light_from[block] ~= direction then
            break
          end
        end
        if game.light_from[block] == direction then
          ground[block] = 31
        end
        moved = true
        goto next_block
      end
      ground[block] = 31
      ground[to] = 29
      game.light_from[block] = 4
      game.light_from[to] = direction
      reserved[to] = true
      cells[2] = to
      moved = true
    end
    ::next_block::
  end
  return moved, changed
end

-- One animal takes its own step, by the rules of ShoveyAnimalsTick: it turns
-- freely and turns back only when that is its sole way out. `roll` picks
-- among its ways. Returns the cell it moved to, or -1 when it stays.
function rules.ShoveyAnimalStep(game, at, roll)
  if game.won or game.lost or at < 0 or at >= rules.SHOVEY_CELLS then
    return -1
  end
  local ground, objects, player = game.ground, game.objects, game.player
  local kind = ground[at]
  if not rules.ShoveyAnimal(kind) then
    return -1
  end
  local aquatic = rules.ShoveyFish(kind)
  local direction = game.light_from[at]
  local backward = direction >= 0 and direction <= 3 and (direction + 2) % 4 or -1
  local choices = {}
  local count = 0
  local reverse = -1
  for facing = 0, 3 do
    do
      local to = rules.ShoveyNeighbor(at, facing)
      if to < 0 or to == player or objects[to] ~= 0 then
        goto next_step_direction
      end
      if aquatic then
        if ground[to] ~= 64 or game.tiles[to] ~= 64 then
          goto next_step_direction
        end
      elseif ground[to] ~= 0 then
        goto next_step_direction
      end
      if facing == backward then
        reverse = facing
        goto next_step_direction
      end
      choices[count] = facing
      count = count + 1
    end
    ::next_step_direction::
  end
  local facing = reverse
  if count > 0 then facing = choices[roll % count] end
  if facing < 0 then return -1 end
  local to = rules.ShoveyNeighbor(at, facing)
  ground[at] = (aquatic) and 64 or 0
  game.light_from[at] = 4
  ground[to] = kind
  game.light_from[to] = facing
  return to
end

return rules
