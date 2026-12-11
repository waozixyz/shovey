local art = require("../pixel/art")
local commands = require("./commands")
local scenery = require("./scenery")
local data = require("./authoring")
local board = require("../../game/play/shovey_board")

local args = commands.args()
assert(#args >= 1 and #args <= 2, "usage: scenery-picture LEVEL [LEVELS_FILE]")
local number = assert(commands.count(args[1]), "invalid level number")
local path = args[2] or (data.read("levels/classic.json") and "levels/classic.json" or "levels/approved.json")
local campaign = commands.campaign(path)
local entry = assert(campaign.levels[number], "no such level")
local raw, route = data.entry(entry, true)
local hex = data.hex(assert(data.readBoard(raw), "the board cannot be read"))
local dressed, marks = scenery.dress(hex, route, number)
local before, after = assert(data.game(hex, 1)), assert(data.game(dressed, 1))
local gap, top, width, height = 28, 56, 528, 880

art.setup("Shovey scenery picture", gap + 3 * (width + gap), top + height + gap, function(sheet)
  local captions = { "Before", "After", "After, with the win path" }
  for panel, caption in ipairs(captions) do
    local x = gap + (panel - 1) * (width + gap)
    love.graphics.setColor(0.08, 0.10, 0.09)
    love.graphics.printf(caption, x, 15, width, "center")
    local grid = art.board(sheet, panel == 1 and before or after, x, top, width, height, false)
    if panel == 3 then
      for at = 0, 239 do
        if marks.steps[at] or marks.placed[at] then
          local left, y = board.cellPosition(grid, at)
          local inset = marks.steps[at] and 4 or 2
          if marks.steps[at] then love.graphics.setColor(1, 140 / 255, 40 / 255, 120 / 255)
          else love.graphics.setColor(40 / 255, 170 / 255, 200 / 255, 70 / 255) end
          local size = grid.cell - inset * 2
          love.graphics.rectangle("fill", left + inset, y + inset, size, size, 6)
        end
      end
    end
  end
end)
