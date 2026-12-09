local theme = require("./shovey_theme")
local progress = require("./progress")
local engine = require("./engine")
local board = require("./shovey_board")
local text = require("./locales").text
local selector = {}

function selector.draw(view)
  local width, height = view.width, view.height
  theme.header(view, 56, "")
  theme.icon(view, 8, 6, 44, "assets/shovey/controls/back.png", function() view:back() end, true)
  theme.art("assets/shovey/shop/coins.png", 56, 5, 20, 20)
  theme.text(tostring(view.coins or 0), 78, 4, 38, 22, 14, "left")
  theme.text(text("shovey_levels"), 128, 6, width - 256, 44, 20)
  theme.box(width - 120, 6, 108, 44, theme.base, theme.border, 14)
  theme.text(text("shovey_continue"), width - 115, 6, 98, 44, 16, "center", nil, true)
  theme.hit(view, width - 120, 6, 108, 44, function() view:resume() end)
  theme.text(text("shovey_map"), 52, 28, 72, 24, 13, "left", nil, true)
  theme.hit(view, 52, 28, 72, 24, function() view:open("map") end)
  local columns = math.max(2, math.floor((width - 24) / 112))
  local cell = (width - 32 - (columns - 1) * 8) / columns
  local previewHeight = (cell - 12) * (view.landscape and 3 / 5 or 5 / 3)
  local rowHeight = math.floor(previewHeight + 60)
  local window = height - 80
  view.scrollMax = math.max(0, math.ceil(view.campaign.count / columns) * rowHeight - window)
  if view.focusLevel then
    view.scroll = math.min(view.scrollMax, math.floor((view.focusLevel - 1) / columns) * rowHeight)
    view.focusLevel = nil
  end
  theme.clip(view, 16, 64, width - 32, window)
  local firstRow = math.floor(view.scroll / rowHeight)
  local lastRow = math.floor((view.scroll + window) / rowHeight)
  for number = firstRow * columns + 1, math.min(view.campaign.count, (lastRow + 1) * columns) do
    local x = 16 + (number - 1) % columns * (cell + 8)
    local y = 64 + math.floor((number - 1) / columns) * rowHeight - view.scroll
    local unlocked = progress.ShoveyLevelUnlocked(view.campaign, view.progress, number)
    local completed = view.progress.completed[number]
    theme.box(x, y, cell, previewHeight + 52, theme.base, completed and theme.selected or theme.border, 12)
    if unlocked then
      local preview = view.previews[number]
      if not preview then
        preview = {}
        assert(engine.ShoveyLoad(view.campaign, preview, number))
        view.previews[number] = preview
      end
      local grid = board.layout(x + 6, y + 6, cell - 12, previewHeight, view.landscape, false)
      board.draw(view.sheet, preview, grid, board.layers(preview, 0, view.landscape), 0, true)
      theme.hit(view, x, y, cell, previewHeight + 52, function() view:play(number, true) end)
    end
    theme.text(tostring(number), x + 10, y + previewHeight + 12, cell - 48, 28, 18, "left")
    if not unlocked then
      local cx, cy = x + cell / 2, y + previewHeight / 2 + 4
      theme.color(0x958873)
      love.graphics.setLineWidth(1.6)
      love.graphics.line(cx - 6, cy - 3, cx - 6, cy + 8, cx + 6, cy + 8, cx + 6, cy - 3, cx - 6, cy - 3)
      love.graphics.line(cx - 4, cy - 3, cx - 4, cy - 7, cx - 2, cy - 9, cx + 2, cy - 9, cx + 4, cy - 7, cx + 4, cy - 3)
      love.graphics.setLineWidth(1)
    elseif completed then
      theme.text("✓", x + cell - 32, y + previewHeight + 12, 28, 28, 18, "center", theme.selected)
    end
  end
  theme.unclip(view)
end

return selector
