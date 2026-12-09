local theme = require("./shovey_theme")
local progress = require("./progress")
local engine = require("./engine")
local board = require("./shovey_board")
local text = require("./locales").text
local selector = {}

function selector.draw(view)
  local width, height = view.width, view.height
  theme.header(view, 56, text("shovey_levels"), function() view:back() end)
  theme.action(view, width - 110, 7, 100, 42, text("shovey_continue"), function() view:resume() end, true)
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
    theme.text(tostring(number), x + 6, y + previewHeight + 6, cell - 12, 24, 18)
    local status = not unlocked and "shovey_locked" or (completed and "shovey_completed" or "shovey_available")
    theme.text(text(status), x + 6, y + previewHeight + 30, cell - 12, 18, 12, "center", nil, true)
  end
  theme.unclip(view)
end

return selector
