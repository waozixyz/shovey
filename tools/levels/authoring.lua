-- The developer tools share Classic's engine, board dimensions and disk format.
local rules = require("../../game/puzzle/rules")
local replay = require("../../game/puzzle/level_replay")
local levels = require("../../game/puzzle/levels")
local json = require("../../game/puzzle/json")
local data = { cells = 240, width = 12, height = 20, hexLength = 1440, routeLimit = 60000 }
local fields = { "cells", "tiles", "decorations" }

function data.read(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read("*a")
  file:close()
  return text
end

function data.quote(text)
  return "'" .. string.gsub(text, "'", "'\\''") .. "'"
end

function data.exec(command)
  local result = os.execute(command)
  return result == true or result == 0
end

function data.mkdir(path)
  return data.exec("mkdir -p -- " .. data.quote(path))
end

local sequence = 0
function data.write(path, text, expected)
  sequence = sequence + 1
  local identity = string.match(data.read("/proc/self/stat") or "", "^%d+") or tostring(os.time())
  local temporary = path .. ".new-" .. identity .. "-" .. sequence
  local file, reason = io.open(temporary, "wb")
  if not file then return nil, reason end
  local written = file:write(text)
  local closed = file:close()
  if not written or not closed or (expected and data.read(path) ~= expected) then
    os.remove(temporary)
    return nil, "File changed or could not be written"
  end
  local saved, failure = os.rename(temporary, path)
  if not saved then os.remove(temporary) end
  return saved, failure
end

function data.decode(text)
  if text then
    local ok, document = pcall(json.decode, text)
    if ok and type(document) == "table" then return document end
  end
end

function data.document(path)
  local text = data.read(path)
  return data.decode(text), text
end

-- Use the existing indent-one campaign layout and preserve extra fields.
local function quoteJson(text)
  return '"' .. string.gsub(text, '[%z\1-\31\\"]', function(c)
    local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
    return escapes[c] or string.format("\\u%04x", string.byte(c))
  end) .. '"'
end

local arrays = { levels = true, hidden_levels = true, cells = true, tiles = true, decorations = true, boards = true }
local ordered = {
  edition = 1, width = 2, height = 3, note = 4, levels = 5, hidden_levels = 6,
  number = 7, name = 8, cells = 9, tiles = 10, decorations = 11, solution = 12,
}

local function serialize(value, depth, key)
  if value == json.null then return "null" end
  if type(value) == "string" then return quoteJson(value) end
  if type(value) ~= "table" then return tostring(value) end
  local items = {}
  local pad = string.rep(" ", depth + 1)
  local array = #value > 0 or arrays[key]
  if array then
    for index, item in ipairs(value) do items[index] = pad .. serialize(item, depth + 1) end
  else
    local keys = {}
    for field in pairs(value) do keys[#keys + 1] = field end
    table.sort(keys, function(a, b)
      local orderA, orderB = ordered[a] or 100, ordered[b] or 100
      if orderA == orderB then return a < b end
      return orderA < orderB
    end)
    for index, field in ipairs(keys) do
      items[index] = pad .. quoteJson(field) .. ": " .. serialize(value[field], depth + 1, field)
    end
  end
  local open, close = array and "[" or "{", array and "]" or "}"
  if #items == 0 then return open .. close end
  return open .. "\n" .. table.concat(items, ",\n") .. "\n" .. string.rep(" ", depth) .. close
end

function data.json(document)
  return serialize(document, 0) .. "\n"
end

function data.readBoard(hex)
  if type(hex) ~= "string" or (#hex ~= 480 and #hex ~= 960 and #hex ~= 1440) or
    string.find(hex, "[^0-9a-fA-F]") then return nil end
  hex = string.lower(hex)
  local board = { ground = {}, tiles = {}, decorations = {} }
  for at = 0, 239 do
    local kind = rules.ShoveyByte(hex, at * 2)
    local tile = #hex >= 960 and rules.ShoveyByte(hex, (at + 240) * 2) or rules.ShoveyDefaultTile(kind)
    local decor = #hex == 1440 and rules.ShoveyByte(hex, (at + 480) * 2) or 0
    if decor >= 79 and decor <= 81 then decor = 0 end
    if kind == 62 then kind, tile = 71, 12 end
    if kind ~= 0 and rules.ShoveyTerrain(kind) and not rules.ShoveyCosmeticTile(kind) then
      kind, tile = 0, kind
    end
    if tile == 62 or tile == 71 then
      tile = tile == 62 and 12 or 0
      if kind == 0 then kind = 71 end
    end
    if tile >= 66 and tile <= 69 and kind == 0 then kind, tile = tile, 0 end
    if tile >= 57 and tile <= 59 then decor, tile = tile, 0 end
    if not rules.ShoveyTile(tile) or not rules.ShoveyDecoration(decor) then return nil end
    board.ground[at], board.tiles[at], board.decorations[at] = kind, tile, decor
  end
  return board
end

function data.hex(board)
  local output = {}
  for _, layer in ipairs({ board.ground, board.tiles, board.decorations }) do
    for at = 0, 239 do output[#output + 1] = string.format("%02x", layer[at]) end
  end
  return table.concat(output)
end

function data.empty()
  local rows = { string.rep("0c", 12) }
  for row = 2, 19 do rows[row] = "0c" .. string.rep("00", 10) .. "0c" end
  rows[20] = rows[1]
  return data.hex(data.readBoard(table.concat(rows)))
end

function data.entry(entry, useVariant)
  if type(entry) ~= "table" or type(entry.cells) ~= "table" then return nil end
  local source = entry
  if not useVariant and entry.engine_variant then
    source = { cells = entry.cells, tiles = entry.tiles, decorations = entry.decorations, solution = entry.solution }
  end
  local ok, hex, route = pcall(levels.LevelData, source)
  if ok then return hex, route end
end

function data.put(entry, hex, route)
  for layer, name in ipairs(fields) do
    local rows = {}
    for row = 1, 20 do
      local start = (layer - 1) * 480 + (row - 1) * 24 + 1
      rows[row] = string.sub(hex, start, start + 23)
    end
    entry[name] = rows
  end
  entry.solution = route
  entry.engine_variant = nil
  return entry
end

function data.validRoute(route, empty)
  return type(route) == "string" and #route <= data.routeLimit and (empty or #route > 0) and
    not string.find(route, "[^0123ft]")
end

function data.game(hex, level)
  local game = {}
  if rules.ShoveyLoadData(game, level or 1, hex) then return game end
end

function data.run(hex, level, route)
  if not data.validRoute(route, true) then return nil end
  local game = data.game(hex, level)
  if not game then return nil end
  for at = 1, #route do
    if game.won or game.lost then break end
    replay.action(game, string.sub(route, at, at))
  end
  return game
end

function data.wins(hex, level, route)
  local game = data.run(hex, level, route)
  return game and game.won and not game.lost
end

function data.sameGame(a, b, ignorePlayer)
  if not a or not b then return false end
  for _, key in ipairs({ "powers", "keys", "won", "lost", "target_hit" }) do
    if a[key] ~= b[key] then return false end
  end
  if not ignorePlayer and (a.player ~= b.player or a.direction ~= b.direction) then return false end
  for _, key in ipairs({ "ground", "objects", "tiles", "decorations", "light_from" }) do
    for at = 0, 239 do
      if a[key][at] ~= b[key][at] then return false end
    end
  end
  return true
end

return data
