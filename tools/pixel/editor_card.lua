local art = require("./art")
local data = require("../levels/authoring")
local edit = require("../../game/editor/edit")
local atlas = require("../../game/ui/sprite_atlas")
local board = require("../../game/play/shovey_board")
local orientation = require("../../game/ui/orientation")

local courtyard = edit.new()
local pieces = { { 9, 23 }, { 18, 36 }, { 9, 63 }, { 18, 96 }, { 1, 66 }, { 4, 112 }, { 2, 129 }, { 5, 133 },
  { 33, 145 }, { 34, 157 }, { 21, 186 } }
for _, piece in ipairs(pieces) do edit.paint(courtyard, piece[1], piece[2]) end
for _, wall in ipairs({ 47, 67, 87, 107, 127, 52, 72, 92, 172, 173 }) do edit.paint(courtyard, 12, wall) end
local game = assert(data.game(data.hex(courtyard), 1))
game.direction = 2

local function palette(sheet, x, y, columns, pictures, selected)
  for index, kind in ipairs(pictures) do
    local left, top = x + (index - 1) % columns * 40, y + math.floor((index - 1) / columns) * 40
    if index == selected then love.graphics.setColor(86 / 255, 160 / 255, 140 / 255)
    else love.graphics.setColor(214 / 255, 222 / 255, 218 / 255) end
    love.graphics.rectangle("fill", left - 3, top - 3, 40, 40, 6)
    love.graphics.setColor(1, 1, 1)
    atlas.draw(sheet, "tile-0", false, left, top, 34, 34)
    atlas.draw(sheet, board.KindSprite(game, kind, -1, 0, false), false, left, top, 34, 34)
  end
end

art.setup("Shovey editor card", 480, 288, function(sheet)
  local grid = art.board(sheet, game, 10, 10, 320, 192, true)
  local x, y = board.cellPosition(grid, orientation.BoardLogicalIndex(109, true))
  love.graphics.setColor(1, 196 / 255, 110 / 255, 140 / 255)
  love.graphics.rectangle("fill", x - 1, y - 1, grid.cell + 2, grid.cell + 2, 2)
  palette(sheet, 13, 222, 7, { 9, 18, 1, 4, 12, 33, 21 }, 1)
  palette(sheet, 351, 22, 3, { 2, 5, 3, 6, 7, 19, 34, 36, 38, 15, 16, 17 }, 5)
end)
