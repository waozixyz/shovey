local rules = require("./rules")
local levels = require("./levels")
local engine = {}
local cells = rules.SHOVEY_CELLS

function engine.ShoveyLevelCount(campaign)
  return campaign.count
end

function engine.ShoveyFinaleLevel(campaign)
  return campaign.count + 1
end

function engine.ShoveyLevelLimit(campaign)
  return math.max(campaign.count, levels.SHOVEY_LIVE_MAX)
end

function engine.ShoveySecret(level)
  return level == levels.SHOVEY_SECRET_UP or level == levels.SHOVEY_SECRET_DOWN or level == levels.CHEST_LEVEL
end

-- Keep the normalized scenery separate from mutable game layers. The first
-- checkpoint can then compare them without decoding the level a second time.
local originalData, originalLevel, original
local function keepOriginal(campaign, game, level, data)
  if data ~= originalData or level ~= originalLevel then
    local sourceTiles, sourceDecorations = game.tiles, game.decorations
    local tiles, decorations = {}, {}
    for at = 0, cells - 1 do
      tiles[at], decorations[at] = sourceTiles[at], sourceDecorations[at]
    end
    original = { tiles = tiles, decorations = decorations }
    originalData, originalLevel = data, level
  end
  game.finale_level = engine.ShoveyFinaleLevel(campaign)
end

function engine.ShoveyLoad(campaign, game, level)
  local data = levels.ShoveyLevelData(campaign, level)
  if not rules.ShoveyLoadData(game, level, data) then
    return false
  end
  keepOriginal(campaign, game, level, data)
  return true
end

-- Loads a level a part at a time, as rules.ShoveyLoadPart does.
function engine.ShoveyLoadPart(campaign, state, game, level)
  local data = levels.ShoveyLevelData(campaign, level)
  local loaded = rules.ShoveyLoadPart(state, game, level, data)
  if loaded then keepOriginal(campaign, game, level, data) end
  return loaded
end

-- A checkpoint writes three bytes for each of the 240 cells. Reuse their
-- spellings instead of building a two-element table for every byte.
-- Ground zero is common. Keep it in the first array slot of the empty-cell cache.
local bytes, empty = {}, {}
for value = 0, 255 do
  bytes[value] = string.format("%02x", value)
  empty[value + 1] = bytes[value] .. "0004" -- no object and no light direction
end

-- The comparison board is read-only. Key it by the actual level string so a
-- downloaded replacement or editor change at the same level invalidates it.
local function originalBoard(campaign, level)
  local data = levels.ShoveyLevelData(campaign, level)
  if data ~= originalData or level ~= originalLevel then
    original = rules.ShoveyReadLayers(data)
    originalData, originalLevel = data, level
  end
  return original
end

local function cellData(source, game)
  local fields = {}
  local same = source ~= nil
  local originalTiles, originalDecorations = source and source.tiles, source and source.decorations
  local decorated = false
  local ground, objects, light = game.ground, game.objects, game.light_from
  local tiles, decorations = game.tiles, game.decorations
  for at = 0, cells - 1 do
    local object, direction = objects[at], light[at]
    if object == 0 and direction == 4 then
      fields[at + 1] = empty[ground[at] + 1]
    else
      fields[at + 1] = bytes[ground[at]] .. bytes[object] .. bytes[direction]
    end
    same = same and tiles[at] == originalTiles[at] and decorations[at] == originalDecorations[at]
  end
  if not same then
    -- Keep the scenery as one suffix. Ordinary pushes change only the first
    -- 240 fields. A tile or decoration change invalidates the entire cache.
    local scenery = {}
    for at = 0, cells - 1 do
      scenery[at + 1] = bytes[tiles[at]]
      -- P2 inherits the level's decorations, even when the new layer is empty.
      decorated = decorated or decorations[at] ~= 0 or (originalDecorations and originalDecorations[at] ~= 0)
    end
    if decorated then
      for at = 0, cells - 1 do
        scenery[cells + at + 1] = bytes[decorations[at]]
      end
    end
    fields[cells + 1] = table.concat(scenery)
  end
  return same and "P1" or decorated and "P3" or "P2", table.concat(fields), fields
end

-- A move writes only its own cells into the tracked cache. The next save joins
-- them. Returns false when the cache has to be built anew.
function engine.ShoveySaveChanges(cache, game, changes)
  local fields = cache.fields
  if not fields or cache.ground ~= game.ground or changes.tiles then return false end
  for index = 1, #changes do
    local at = changes[index]
    fields[at + 1] = bytes[game.ground[at]] .. bytes[game.objects[at]] .. bytes[game.light_from[at]]
  end
  if #changes > 0 then cache.data = nil end
  return true
end

function engine.ShoveySave(campaign, game, cache)
  local source = originalBoard(campaign, game.level)
  local version, data
  -- The player discards its tracked cache on every cell-changing action
  -- and tick. Other callers can mutate cells directly, so compare a copy.
  if cache and cache.source == source and ((cache.tracked and cache.ground == game.ground) or
      (cache.board and rules.ShoveySameCells(cache.board, game))) then
    if not cache.data then cache.data = table.concat(cache.fields) end
    version, data = cache.version, cache.data
  else
    local fields
    version, data, fields = cellData(source, game)
    if cache then
      if cache.tracked then cache.ground, cache.fields = game.ground, fields else cache.board = rules.ShoveyCopy(game) end
      -- A copy made for the older cells does not belong to these.
      cache.source, cache.previous, cache.reacting = source, nil, nil
      cache.version, cache.data = version, data
    end
  end
  return table.concat({ version, bytes[game.level % 256], bytes[game.player % 256], bytes[game.direction % 256],
    bytes[game.powers % 256], bytes[game.keys % 256], string.format("%08x%08x", game.moves % 4294967296, game.teleports % 4294967296),
    game.won and "01" or "00", game.lost and "01" or "00", data })
end

local function restoreCells(restored, text)
  local byte = rules.ShoveyByte
  local grounds, objects, lights = restored.ground, restored.objects, restored.light_from
  local sub, blank = string.sub, empty[1]
  for at = 0, cells - 1 do
    local offset = 32 + at * 6
    -- Recognize the complete empty cell. All other spellings need validation.
    if sub(text, offset + 1, offset + 6) == blank then
      grounds[at], objects[at], lights[at] = 0, 0, 4
    else
      local ground = byte(text, offset)
      local object = byte(text, offset + 2)
      local light = byte(text, offset + 4)
      if ground < 0 or (not rules.ShoveyCellKind(ground) and not rules.ShoveyBlockingDecoration(ground) and
        ground ~= rules.SHOVEY_CAVE_WALL and ground ~= rules.SHOVEY_LAVA) or
        object < 0 or (object ~= 0 and not rules.ShoveyMovable(object)) or light < 0 or light > 4 then
        return false
      end
      if ground == rules.SHOVEY_BARREL and object == 0 then
        ground = rules.ShoveyCosmeticTile(restored.tiles[at]) and 0 or restored.tiles[at]
        object = rules.SHOVEY_BARREL
        restored.decorations[at] = 0
      end
      if rules.ShoveyMovable(ground) or ground == 10 or ground == 22 or ground == 24 or ground == 32 then
        return false
      end
      grounds[at], objects[at], lights[at] = ground, object, light
    end
  end
  return true
end

function engine.ShoveyRestore(campaign, game, text)
  local header = string.sub(text, 1, 2)
  local decorated = #text == 2432 and header == "P3"
  local layered = decorated or (#text == 1952 and header == "P2")
  if not layered and (#text ~= 1472 or header ~= "P1") then
    return false
  end

  local byte = rules.ShoveyByte
  local restored = {
    level = byte(text, 2), player = byte(text, 4), direction = byte(text, 6),
    powers = byte(text, 8), keys = byte(text, 10), finale_level = engine.ShoveyFinaleLevel(campaign),
    tiles = {}, decorations = {}, ground = {}, objects = {}, light_from = {},
  }
  if restored.level < 1 or restored.level > engine.ShoveyLevelLimit(campaign) or restored.player < 0 or restored.player >= cells or
    restored.direction < 0 or restored.direction > 3 or restored.powers < 0 or restored.powers > 31 or restored.keys < 0 then
    return false
  end

  -- P3 contains both layers. Earlier formats inherit the missing scenery.
  local source = not decorated and originalBoard(campaign, restored.level)
  for at = 0, cells - 1 do
    local tile = layered and byte(text, 1472 + at * 2) or (source and source.tiles[at] or 0)
    local decoration = decorated and byte(text, 1952 + at * 2) or (source and source.decorations[at] or 0)
    if decoration >= 79 and decoration <= 81 then
      decoration = 0
    end
    if not rules.ShoveyTile(tile) or not rules.ShoveyDecoration(decoration) then
      return false
    end
    restored.tiles[at] = tile
    restored.decorations[at] = decoration
  end

  local moves, teleports = 0, 0
  for index = 0, 7 do
    local move = rules.ShoveyDigit(string.byte(text, 13 + index))
    local teleport = rules.ShoveyDigit(string.byte(text, 21 + index))
    if move < 0 or teleport < 0 or (index == 0 and (move >= 8 or teleport >= 8)) then
      return false
    end
    moves = moves * 16 + move
    teleports = teleports * 16 + teleport
  end
  local won, lost = byte(text, 28), byte(text, 30)
  if won < 0 or won > 1 or lost < 0 or lost > 1 then
    return false
  end
  restored.moves, restored.teleports = moves, teleports
  restored.won, restored.lost = won == 1, lost == 1

  if not restoreCells(restored, text) then return false end
  local player = restored.player
  if restored.objects[player] ~= 0 or restored.ground[player] == 12 or restored.ground[player] == 34 then
    return false
  end
  rules.ShoveyCheckActors(restored)
  for key, value in pairs(restored) do
    game[key] = value
  end
  return true
end

return engine
