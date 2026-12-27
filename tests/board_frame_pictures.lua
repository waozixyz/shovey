-- Compare the visible frame with the full backdrop used during island crossings.
local board = require("../game/play/shovey_board")
local play = require("../game/play/shovey_view")
local orientation = require("../game/ui/orientation")

function love.conf(settings)
  settings.identity = "shovey-board-frame-test"
end

function love.load()
  assert(love.filesystem.setSource("."))
  local view = {}
  for _, size in ipairs({ {480, 820}, {820, 480}, {390, 844}, {377, 661}, {480, 820} }) do
    local w, h = size[1], size[2]
    view.width, view.height = w, h
    local grid = board.layout(8, 52, w - 16, h - 60, orientation.BoardLandscape(w - 16, h - 60), true)
    view.grid = grid
    local canvas = love.graphics.newCanvas(w, h)
    local function picture(crossing)
      view.edge = crossing
      canvas:renderTo(function()
        love.graphics.clear(1, 0, 1, 1)
        play.surround(view)
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.rectangle("fill", grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell)
      end)
      return canvas:newImageData():getString()
    end
    local reference = picture(true)
    assert(picture(false) == reference, "new frame differs at " .. w .. "x" .. h)
    local kept = view.boardFrame
    assert(picture(false) == reference and view.boardFrame == kept, "reused frame differs")
  end
  print("Board frame matches full backdrop before and after resize")
  love.event.quit()
end
