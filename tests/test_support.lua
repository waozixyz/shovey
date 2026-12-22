local levels = require("../game/puzzle/levels")
local rules = require("../game/puzzle/rules")
local fixture = {}

function fixture.read(path)
  local file = assert(io.open(path, "rb"))
  local text = assert(file:read("*a"))
  file:close()
  return text
end

function fixture.campaign(secretText)
  return levels.ReadCampaign(fixture.read("levels/approved.boards"), secretText)
end

function fixture.board(player, level)
  local game = { level = level or 1, player = player or -1, direction = 0,
    powers = 0, keys = 0, moves = 0, teleports = 0, won = false, lost = false, finale_level = -1 }
  for _, name in ipairs({ "objects", "ground", "tiles", "decorations", "light_from" }) do
    game[name] = {}
    for at = 0, rules.SHOVEY_CELLS - 1 do game[name][at] = 0 end
  end
  return game
end

function fixture.hex(cells)
  local text = {}
  for at = 0, rules.SHOVEY_CELLS - 1 do
    text[at + 1] = string.format("%02x", cells[at] or 0)
  end
  return table.concat(text)
end

return fixture
