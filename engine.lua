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

function engine.ShoveyLoad(campaign, game, level)
  if not rules.ShoveyLoadData(game, level, levels.ShoveyLevelData(campaign, level)) then
    return false
  end
  game.finale_level = engine.ShoveyFinaleLevel(campaign)
  return true
end

local function hex(value, width)
  local alphabet = "0123456789abcdef"
  local digits = {}
  for at = width, 1, -1 do
    local digit = value % 16 + 1
    digits[at] = string.sub(alphabet, digit, digit)
    value = math.floor(value / 16)
  end
  return table.concat(digits)
end

function engine.ShoveySave(campaign, game)
  local fields = {
    "P1", hex(game.level, 2), hex(game.player, 2), hex(game.direction, 2),
    hex(game.powers, 2), hex(game.keys, 2), hex(game.moves, 8), hex(game.teleports, 8),
    game.won and "01" or "00", game.lost and "01" or "00",
  }
  for at = 0, cells - 1 do
    fields[#fields + 1] = hex(game.ground[at], 2) .. hex(game.objects[at], 2) .. hex(game.light_from[at], 2)
  end

  local source = {}
  local same = engine.ShoveyLoad(campaign, source, game.level)
  local decorated = false
  for at = 0, cells - 1 do
    same = same and game.tiles[at] == source.tiles[at] and game.decorations[at] == source.decorations[at]
    decorated = decorated or game.decorations[at] ~= 0
  end
  if same then
    return table.concat(fields)
  end
  fields[1] = decorated and "P3" or "P2"
  for at = 0, cells - 1 do
    fields[#fields + 1] = hex(game.tiles[at], 2)
  end
  if decorated then
    for at = 0, cells - 1 do
      fields[#fields + 1] = hex(game.decorations[at], 2)
    end
  end
  return table.concat(fields)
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

  local source = {}
  local known = engine.ShoveyLoad(campaign, source, restored.level)
  for at = 0, cells - 1 do
    local tile = layered and byte(text, 1472 + at * 2) or (known and source.tiles[at] or 0)
    local decoration = decorated and byte(text, 1952 + at * 2) or (known and source.decorations[at] or 0)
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

  for at = 0, cells - 1 do
    local ground = byte(text, 32 + at * 6)
    local object = byte(text, 34 + at * 6)
    local light = byte(text, 36 + at * 6)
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
    restored.ground[at], restored.objects[at], restored.light_from[at] = ground, object, light
  end
  local player = restored.player
  if restored.objects[player] ~= 0 or restored.ground[player] == 12 or restored.ground[player] == 34 then
    return false
  end
  for key, value in pairs(restored) do
    game[key] = value
  end
  return true
end

return engine
