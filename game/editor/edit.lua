local rules = require("../puzzle/rules")
local edit = {}
local cells = rules.SHOVEY_CELLS
local width, height = rules.SHOVEY_WIDTH, rules.SHOVEY_HEIGHT

function edit.read(hex)
  local layers = #hex / (cells * 2)
  if (layers ~= 1 and layers ~= 2 and layers ~= 3) or string.find(hex, "[^0-9A-Fa-f]") then
    return nil
  end
  hex = string.lower(hex)
  local board = { ground = {}, tiles = {}, decorations = {} }
  for at = 0, cells - 1 do
    local ground = rules.ShoveyByte(hex, at * 2)
    local tile = layers >= 2 and rules.ShoveyByte(hex, (at + cells) * 2) or rules.ShoveyDefaultTile(ground)
    local decor = layers == 3 and rules.ShoveyByte(hex, (at + cells * 2) * 2) or 0
    if decor >= 79 and decor <= 81 then decor = 0 end
    if not rules.ShoveyCellKind(ground) or not rules.ShoveyTile(tile) or not rules.ShoveyDecoration(decor) then
      return nil
    end
    board.ground[at], board.tiles[at], board.decorations[at] = ground, tile, decor
  end
  return board
end

function edit.hex(board)
  local layers = 1
  for at = 0, cells - 1 do
    if board.decorations[at] ~= 0 then
      layers = 3
      break
    elseif board.tiles[at] ~= rules.ShoveyDefaultTile(board.ground[at]) then
      layers = 2
    end
  end
  local output, fields = {}, { board.ground, board.tiles, board.decorations }
  for layer = 1, layers do
    for at = 0, cells - 1 do
      output[#output + 1] = string.format("%02x", fields[layer][at])
    end
  end
  return table.concat(output)
end

function edit.player(board)
  for at = 0, cells - 1 do
    if board.ground[at] == 10 then return at end
  end
  return -1
end

function edit.copy(board)
  local copy = { ground = {}, tiles = {}, decorations = {} }
  for at = 0, cells - 1 do
    copy.ground[at], copy.tiles[at], copy.decorations[at] = board.ground[at], board.tiles[at], board.decorations[at]
  end
  return copy
end

local function border(at)
  local x, y = at % width, math.floor(at / width)
  return x == 0 or y == 0 or x == width - 1 or y == height - 1
end

function edit.new()
  local board = { ground = {}, tiles = {}, decorations = {} }
  for at = 0, cells - 1 do
    board.ground[at] = border(at) and 12 or 0
    board.decorations[at] = 0
  end
  board.ground[4 * width + 6], board.ground[15 * width + 6] = 10, 7
  for at = 0, cells - 1 do
    board.tiles[at] = rules.ShoveyDefaultTile(board.ground[at])
  end
  return board
end

local hidden = { [22] = true, [24] = true, [32] = true, [41] = true, [42] = true, [43] = true }

function edit.paint(board, kind, at)
  if at < 0 or at >= cells or kind == rules.SHOVEY_BOAT then
    return false
  end
  local ground, tiles, decorations = board.ground, board.tiles, board.decorations
  local tile = tiles[at]
  if kind >= 512 then
    local decor = kind - 512
    local blocking = rules.ShoveyBlockingDecoration(decor)
    if not rules.ShoveyDecoration(decor) or decorations[at] == decor or (blocking and ground[at] ~= 0) then
      return false
    end
    if blocking and (tile == 12 or rules.ShoveyMossColor(tile) >= 0 or rules.ShoveyDrop(tile) or rules.ShoveySolidDecor(tile)) then
      tiles[at] = 0
    end
    decorations[at] = decor
    return true
  elseif kind >= 256 then
    local nextTile = kind - 256
    if rules.ShoveyDrop(nextTile) then
      if tile == nextTile and ground[at] == 0 and decorations[at] == 0 then return false end
      tiles[at], ground[at], decorations[at] = nextTile, 0, 0
      return true
    end
    if (rules.ShoveyFish(ground[at]) and nextTile ~= 64) or not rules.ShoveyTile(nextTile) or tile == nextTile then
      return false
    end
    tiles[at] = nextTile
    return true
  end
  if not rules.ShoveyCellKind(kind) or hidden[kind] or border(at) or ground[at] == 10 or
    (kind ~= 0 and (rules.ShoveyBlockingDecoration(decorations[at]) or decorations[at] == 141)) then
    return false
  end
  if kind == 0 and decorations[at] ~= 0 then
    ground[at], decorations[at] = 0, 0
    return true
  end
  local fish = rules.ShoveyFish(kind)
  local door = (rules.ShoveyClosedDoor(kind) or rules.ShoveyOpenDoor(kind)) and rules.ShoveyWallFloor(tile) >= 0
  if fish and tile ~= 64 then
    tiles[at] = 64
  elseif not fish and kind ~= 0 and kind ~= rules.SHOVEY_CRACKED_FLOOR and not door and
    (tile == 12 or rules.ShoveyMossColor(tile) >= 0 or rules.ShoveySolidDecor(tile)) then
    tiles[at] = 0
  end
  if ground[at] == kind then
    return tile ~= tiles[at]
  end
  if kind == 10 then
    for cell = 0, cells - 1 do
      if ground[cell] == 10 then
        ground[cell] = 0
        break
      end
    end
  end
  ground[at] = kind
  return true
end

return edit
