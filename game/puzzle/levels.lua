local json = require("./json")
local rules = require("./rules")
local levels = {}

levels.SHOVEY_LIVE_MAX = 500
levels.SHOVEY_SECRET_UP = 1001
levels.SHOVEY_SECRET_DOWN = 1002
levels.CHEST_LEVEL = 1003

local function rowsText(rows)
  assert(type(rows) == "table" and #rows == rules.SHOVEY_HEIGHT, "expected 20 board rows")
  for row = 1, #rows do
    local text = rows[row]
    assert(type(text) == "string" and #text == rules.SHOVEY_WIDTH * 2 and not string.find(text, "[^0-9a-f]"),
      "expected 12 two-digit hex cells in row " .. tostring(row))
  end
  return table.concat(rows)
end

function levels.LevelData(level)
  local variant = level.engine_variant or {}
  local tiles = variant.tiles or level.tiles
  local decorations = variant.decorations or level.decorations
  local data = rowsText(variant.cells or level.cells)
  if tiles then
    data = data .. rowsText(tiles)
  end
  if decorations then
    assert(tiles, "decorations require the tile layer")
    data = data .. rowsText(decorations)
  end
  return data, variant.solution or level.solution or ""
end

function levels.ReadCampaign(text, secretText)
  local document = json.decode(text)
  assert(document.edition == "classic", "expected a Classic campaign")
  assert(not document.width or document.width == rules.SHOVEY_WIDTH, "invalid campaign width")
  assert(not document.height or document.height == rules.SHOVEY_HEIGHT, "invalid campaign height")
  local entries = document.levels
  assert(#entries > 0 and #entries <= levels.SHOVEY_LIVE_MAX, "invalid campaign size")
  local campaign = { boards = {}, solutions = {}, count = #entries }
  for number = 1, #entries do
    local entry = entries[number]
    assert(entry.number == number, "campaign levels must be numbered sequentially")
    campaign.boards[number], campaign.solutions[number] = levels.LevelData(entry)
  end
  for _, entry in ipairs(document.hidden_levels or {}) do
    if entry.name == "29a" then
      campaign.boards[levels.CHEST_LEVEL], campaign.solutions[levels.CHEST_LEVEL] = levels.LevelData(entry)
    end
  end
  if secretText then
    local secret = json.decode(secretText).levels
    for side = 1, 2 do
      campaign.boards[1000 + side], campaign.solutions[1000 + side] = levels.LevelData(secret[side])
    end
  end
  return campaign
end

function levels.ShoveyLevelData(campaign, number)
  return campaign.boards[number] or ""
end

function levels.ShoveyLevelSolution(campaign, number)
  return campaign.solutions[number] or ""
end

return levels
