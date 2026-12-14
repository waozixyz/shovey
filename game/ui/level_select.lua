local theme = require("./shovey_theme")
local progress = require("../profile/progress")
local results = require("../profile/level_results")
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

-- Touch events may arrive in batches. Accumulate their displacement before
-- estimating release speed, and integrate friction independently of frame rate.
function selector.drag(pointer, dy)
  local now = love.timer.getTime()
  local elapsed = now - pointer.sampleAt
  pointer.distance = (pointer.distance or 0) - dy
  if elapsed < 0.008 then return end
  local speed = math.max(-4200, math.min(4200, pointer.distance / elapsed))
  local weight = math.min(1, elapsed * 25)
  pointer.velocity = speed * weight + (pointer.velocity or speed) * (1 - weight)
  pointer.sampleAt, pointer.distance = now, 0
end

function selector.scrolling(view)
  return view.levelVelocity or (view.pointer and view.pointer.scrolled) or
    (view.lastWheel and view.now - view.lastWheel < 0.12)
end

function selector.coast(view, dt)
  local decay = 0.01 ^ dt
  local next = view.scroll + view.levelVelocity * (1 - decay) / 4.60517
  view.scroll = math.max(0, math.min(view.scrollMax, next))
  view.levelVelocity = view.levelVelocity * decay
  if math.abs(view.levelVelocity) < 24 or next ~= view.scroll then view.levelVelocity = nil end
end

local function lock(x, y)
  love.graphics.setLineWidth(1)
  love.graphics.line(x - 3.5, y - 2, x - 3.5, y + 4, x + 3.5, y + 4,
    x + 3.5, y - 2, x - 3.5, y - 2)
  love.graphics.line(x - 2, y - 2, x - 2, y - 4, x - 1, y - 5, x + 1, y - 5, x + 2, y - 4, x + 2, y - 2)
  love.graphics.line(x, y, x, y + 2)
end

-- A thumbnail only depends on the board and its orientation. Render it once
-- at a fixed tile size so resizing the window never rebuilds the puzzle.
local function thumbnail(view, number, width, height)
  local shipped = view.campaignUpdates.live.shipped
  if shipped.boards[number] == view.campaign.boards[number] then
    local folder = view.landscape and "levels-landscape" or "levels"
    return love.graphics.newImage("assets/shovey/previews/" .. folder .. "/" .. number .. ".png")
  end
  -- Downloaded boards use their actual tiles, even if the level number is unchanged.
  local game = {}
  assert(engine.ShoveyLoad(view.campaign, game, number))
  local image = love.graphics.newCanvas(width, height)
  image:renderTo(function()
    local grid = board.layout(0, 0, width, height, view.landscape, false)
    board.draw(view.sheet, game, grid, board.layers(game, 0, view.landscape), 0, true)
  end)
  return image
end

function selector.draw(view)
  local width, height = view.width, view.height
  theme.header(view, 56, "")
  theme.box(8, 6, 44, 44, 0xd6d5bf, nil, 10)
  theme.color(theme.textColor)
  love.graphics.setLineWidth(1)
  love.graphics.line(32, 23, 27.5, 28, 32, 32.5)
  theme.hit(view, 8, 6, 44, 44, function() view:back() end, 10, "back")
  theme.text(text("shovey_levels"), 60, 6, width - 188, 44, 18, "center", nil, true)
  theme.box(width - 120, 6, 108, 44, 0xd6d5bf, nil, 10)
  theme.text(text("shovey_continue"), width - 115, 6, 98, 44, 12, "center", nil, true)
  theme.hit(view, width - 120, 6, 108, 44, function() view:resume() end, 10, "continue")
  local columns = math.max(2, math.floor((width - 24) / 112))
  local cell = (width - 42 - (columns - 1) * 8) / columns
  local previewHeight = (cell - 12) * (view.landscape and 3 / 5 or 5 / 3)
  local rowHeight = math.floor(previewHeight + 60)
  local window = math.max(0, height - 80)
  local content = math.ceil(view.campaign.count / columns) * rowHeight
  view.scrollMax = math.max(0, content - window)
  if view.focusLevel then
    view.scroll = math.min(view.scrollMax, math.floor((view.focusLevel - 1) / columns) * rowHeight)
    view.focusLevel = nil
  end
  view.scroll = math.max(0, math.min(view.scroll, view.scrollMax))
  view.levelStep = rowHeight / 2
  local firstRow = math.floor(view.scroll / rowHeight)
  local first = firstRow * columns + 1
  local last = math.min(view.campaign.count, math.ceil((view.scroll + window) / rowHeight) * columns)
  local w, h = view.landscape and 200 or 120, view.landscape and 120 or 200
  if view.previewLandscape ~= view.landscape then
    view.previewLandscape, view.previews = view.landscape, {}
  end
  -- Keep two rows on either side for short reversals, even in long campaigns.
  for number in pairs(view.previews) do
    if number < first - columns * 2 or number > last + columns * 2 then view.previews[number] = nil end
  end
  for number = first, last do
    if not view.previews[number] and progress.ShoveyLevelUnlocked(view.campaign, view.progress, number) then
      view.previews[number] = thumbnail(view, number, w, h)
    end
  end
  local owner, scrolling = account.owner(), selector.scrolling(view)
  theme.scrollClip(view, 16, 64, width - 42, window)
  for number = first, last do
    local x = 16 + (number - 1) % columns * (cell + 8)
    local y = 64 + math.floor((number - 1) / columns) * rowHeight - view.scroll
    local unlocked = progress.ShoveyLevelUnlocked(view.campaign, view.progress, number)
    local completed = view.progress.completed[number]
    local fill = completed and 0xd0dcc2 or (unlocked and 0xd6d5bf or 0xe3dfcb)
    theme.box(x, y, cell, previewHeight + 52, fill, nil, 10)
    if unlocked then
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.draw(view.previews[number], x + 6, y + 6, 0, (cell - 12) / w, previewHeight / h)
      theme.hit(view, x, y, cell, previewHeight + 52, function() view:play(number, true) end, 10, "level-" .. number)
    end
    theme.text(tostring(number), x + 10, y + previewHeight + 3, cell - 20, 24, 16, "center")
    if not unlocked then
      theme.color(0x737f6f)
      lock(x + cell / 2, y + previewHeight / 2 + 4)
    else
      local stars = results.classicBest(view, owner, number).stars
      for index = 1, 3 do
        theme.star(x + cell / 2 + (index - 2) * 22, y + previewHeight + 36, 9, index <= stars)
      end
    end
    if completed and view.levelReplay and view.levelReplay:dot(number,
      levels.ShoveyLevelData(view.campaign, number), completed, owner, scrolling) then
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
