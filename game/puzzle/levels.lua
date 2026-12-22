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

-- The two private levels beside the campaign, which stay JSON.
local function readSecret(campaign, secretText)
  if not secretText then return end
  local secret = json.decode(secretText).levels
  for side = 1, 2 do
    campaign.boards[1000 + side], campaign.solutions[1000 + side] = levels.LevelData(secret[side])
  end
end

-- levels/approved.boards, written and checked by scripts/level_boards.py: a
-- header and the level count, then a board line and a solution line for each
-- level, then the same two for the hidden level 29a after its name.
function levels.ReadCampaign(text, secretText)
  local line = string.gmatch(text, "([^\n]*)\n")
  assert(line() == "SHOVEYBOARDS 1", "expected a Shovey level file")
  local count = tonumber(line())
  assert(count and count > 0 and count <= levels.SHOVEY_LIVE_MAX, "invalid campaign size")
  local campaign = { boards = {}, solutions = {}, count = count }
  for number = 1, count do
    local board, solution = line(), line()
    if not solution then error("the level file ends early") end
    campaign.boards[number], campaign.solutions[number] = board, solution
  end
  if line() == "29a" then
    campaign.boards[levels.CHEST_LEVEL], campaign.solutions[levels.CHEST_LEVEL] = line(), line()
  end
  readSecret(campaign, secretText)
  return campaign
end

function levels.ShoveyLevelData(campaign, number)
  return campaign.boards[number] or ""
end

function levels.ShoveyLevelSolution(campaign, number)
  return campaign.solutions[number] or ""
end

return levels
