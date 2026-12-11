local theme = require("../ui/shovey_theme")
local progress = require("../profile/progress")
local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local account = require("../profile/account")
local board = require("../play/shovey_board")
local text = require("../i18n/locales").text
local selector = {}

function selector.focus(played, unlocked, count)
  local level = played or 0
  if level < 1 or level > count then level = unlocked end
  return math.min(count, math.max(1, level))
end

local function lock(x, y)
  love.graphics.setLineWidth(1)
  love.graphics.line(x - 3.5, y - 2, x - 3.5, y + 4, x + 3.5, y + 4,
    x + 3.5, y - 2, x - 3.5, y - 2)
  love.graphics.line(x - 2, y - 2, x - 2, y - 4, x - 1, y - 5, x + 1, y - 5, x + 2, y - 4, x + 2, y - 2)
  love.graphics.line(x, y, x, y + 2)
end

function selector.draw(view)
  local width, height = view.width, view.height
  theme.header(view, 56, "")
  theme.box(8, 6, 44, 44, 0xd6d5bf, nil, 10)
  theme.color(theme.textColor)
  love.graphics.setLineWidth(1)
  love.graphics.line(32, 23, 27.5, 28, 32, 32.5)
  theme.hit(view, 8, 6, 44, 44, function() view:back() end, 10, "back")
  theme.art("assets/shovey/shop/coins.png", 56, 7, 16, 16)
  theme.text(tostring(view.coins or 0), 78, 4, 38, 22, 13, "left")
  local heading = 128
  if not view.mini and not view.hostRoot then
    local x = 112
    theme.box(x, 6, 44, 44, 0xd6d5bf, nil, 10)
    theme.color(theme.textColor)
    love.graphics.polygon("line", x + 11, 20, x + 18, 16, x + 26, 20, x + 33, 16,
      x + 33, 35, x + 26, 39, x + 18, 35, x + 11, 39)
    love.graphics.line(x + 18, 16, x + 18, 35)
    love.graphics.line(x + 26, 20, x + 26, 39)
    theme.hit(view, x, 6, 44, 44, function() view:open("map") end, 10, "world-map")
    heading = 160
  end
  theme.text(text("shovey_levels"), heading, 6, width - heading - 124, 44, 18)
  theme.box(width - 120, 6, 108, 44, 0xd6d5bf, nil, 10)
  theme.text(text("shovey_continue"), width - 115, 6, 98, 44, 12, "center", nil, true)
  theme.hit(view, width - 120, 6, 108, 44, function() view:resume() end, 10, "continue")
  local columns = math.max(2, math.floor((width - 24) / 112))
  local cell = (width - 32 - (columns - 1) * 8) / columns
  local previewHeight = (cell - 12) * (view.landscape and 3 / 5 or 5 / 3)
  local rowHeight = math.floor(previewHeight + 60)
  local window = math.max(0, height - 80)
  local content = math.ceil(view.campaign.count / columns) * rowHeight
  view.scrollMax = math.max(0, content - window)
  if view.focusLevel then
    view.scroll = math.min(view.scrollMax, math.floor((view.focusLevel - 1) / columns) * rowHeight)
    view.focusLevel = nil
  end
  theme.scrollClip(view, 16, 64, width - (view.scrollMax > 0 and 42 or 32), window)
  local firstRow = math.floor(view.scroll / rowHeight)
  local lastRow = math.floor((view.scroll + window) / rowHeight)
  for number = firstRow * columns + 1, math.min(view.campaign.count, (lastRow + 1) * columns) do
    local x = 16 + (number - 1) % columns * (cell + 8)
    local y = 64 + math.floor((number - 1) / columns) * rowHeight - view.scroll
    local unlocked = progress.ShoveyLevelUnlocked(view.campaign, view.progress, number)
    local completed = view.progress.completed[number]
    local fill = completed and 0xd0dcc2 or (unlocked and 0xd6d5bf or 0xe3dfcb)
    theme.box(x, y, cell, previewHeight + 52, fill, nil, 10)
    if unlocked then
      local preview = view.previews[number]
      if not preview then
        preview = {}
        assert(engine.ShoveyLoad(view.campaign, preview, number))
        view.previews[number] = preview
      end
      local grid = board.layout(x + 6, y + 6, cell - 12, previewHeight, view.landscape, false)
      board.draw(view.sheet, preview, grid, board.layers(preview, 0, view.landscape), 0, true)
      theme.hit(view, x, y, cell, previewHeight + 52, function() view:play(number, true) end, 10, "level-" .. number)
    end
    theme.text(tostring(number), x + 10, y + previewHeight + 6, cell - 48, 28, 16, "left")
    if not unlocked then
      theme.color(0x737f6f)
      lock(x + cell / 2, y + previewHeight / 2 + 4)
    elseif completed then
      local cx, cy = x + cell - 18, y + previewHeight + 20
      theme.color(theme.selected)
      love.graphics.line(cx - 4, cy, cx - 1, cy + 3, cx + 5, cy - 3)
    end
    if unlocked and view.levelReplay and view.levelReplay:dot(number,
      levels.ShoveyLevelData(view.campaign, number), completed, account.owner()) then
      theme.color(theme.warning)
      love.graphics.circle("fill", x + cell - 14, y + 14, 4)
    end
  end
  theme.unclip(view)
  if view.scrollMax > 0 then
    local thumb = math.min(window, math.max(56, window * window / content))
    local top = 64 + view.scroll / view.scrollMax * (window - thumb)
    theme.box(width - 24, top, 6, thumb, 0xb3b3a2, nil, 3)
  end
end

return selector
