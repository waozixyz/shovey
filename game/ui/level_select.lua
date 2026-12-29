local theme = require("./shovey_theme")
local progress = require("../profile/progress")
local results = require("../profile/level_results")
local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local account = require("../profile/account")
local board = require("../play/shovey_board")
local text = require("../i18n/locales").text
local frame = require("../shop/shop_frame")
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

local function lock(x, y, size)
  local r = size / 2
  theme.color(0x201633)
  love.graphics.circle("fill", x, y, r)
  theme.color(0x796499)
  love.graphics.circle("line", x, y, r - 1)
  theme.box(x - r * 0.34, y - r * 0.56, r * 0.68, r * 0.8, 0xffdc8b, nil, r * 0.32)
  theme.box(x - r * 0.19, y - r * 0.42, r * 0.38, r * 0.6, 0x201633, nil, r * 0.18)
  theme.box(x - r * 0.49, y - r * 0.10, r * 0.98, r * 0.68, 0xbe6b32, nil, 4)
  theme.box(x - r * 0.49, y - r * 0.16, r * 0.98, r * 0.64, 0xf4b653, 0xffe5a0, 4)
  theme.color(0x552c35)
  love.graphics.circle("fill", x, y + r * 0.10, r * 0.11)
  love.graphics.polygon("fill", x, y, x - r * 0.09, y + r * 0.34, x + r * 0.09, y + r * 0.34)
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
  return theme.picture(width, height, function()
    local grid = board.layout(0, 0, width, height, view.landscape, false)
    board.draw(view.sheet, game, grid, board.layers(game, 0, view.landscape), 0, true)
  end)
end

local function card(x, y, cell, previewHeight, fill, trim, inset)
  theme.box(x, y + 3, cell, previewHeight + 52, 0x120b20, nil, 12)
  theme.box(x, y, cell, previewHeight + 52, fill, trim, 12)
  theme.box(x + 4, y + 4, cell - 8, previewHeight + 4, 0x211932, inset, 7)
end

-- All locked cards share the same illustration. Keep just the current size,
-- outside the scroll clip, and draw the level number separately.
local function lockedCard(cell, previewHeight)
  return theme.picture(math.ceil(cell), math.ceil(previewHeight + 55), function()
    card(0, 0, cell, previewHeight, 0x342746, 0x796499, 0x503f68)
    local cx = cell / 2
    local cy = previewHeight / 2 + 6
    local size = math.min(62, previewHeight * 0.68, cell * 0.62)
    theme.box(6, 6, cell - 12, previewHeight, 0x41345c, nil, 6)
    for _, sign in ipairs({ -1, 1 }) do
      local sx, sy = cx + sign * (cell - 20) * 0.39, cy - sign * previewHeight * 0.31
      theme.color(0x9c89bf)
      love.graphics.polygon("fill", sx - 3, sy, sx, sy - 6, sx + 3, sy, sx, sy + 6)
    end
    lock(cx, cy, size)
  end)
end

-- Cache only the visible range. Ownership and unlocks are checked every draw.
local function visibleLabels(view, first, last, width)
  local font = theme.font(21)
  local labels = view.lockLabels
  if not labels or labels.font ~= font or labels.width ~= width or labels.last < first or last < labels.first then
    labels = { font = font, width = width, first = first, last = last }
    view.lockLabels = labels
  elseif labels.first ~= first or labels.last ~= last then
    for number = labels.first, first - 1 do labels[number] = nil end
    for number = last + 1, labels.last do labels[number] = nil end
    labels.first, labels.last = first, last
  end
  return labels
end

local function header(view)
  local width = view.width
  theme.box(0, 0, width, 56, 0x271834, 0x986039)
  frame.close(view, 30, 28, "back")
  theme.text(text("shovey_levels"), 58, 4, width - 184, 44, 26, "center", 0xfff3cb, true)
  theme.box(width - 120, 10, 108, 40, 0x993c1f, nil, 18)
  theme.box(width - 120, 6, 108, 40, 0xffc44b, 0xffedaf, 18)
  theme.color(0x703616)
  love.graphics.polygon("fill", width - 107, 19, width - 107, 33, width - 96, 26)
  theme.text(text("shovey_continue"), width - 92, 5, 71, 42, 16, "center", 0x56280f, true)
  theme.hit(view, width - 120, 6, 108, 44, function() view:resume() end, 18, "continue")
end

function selector.draw(view)
  local width, height = view.width, view.height
  frame.garden(view)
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
  local locked = {}
  for number = first, last do
    if progress.ShoveyLevelUnlocked(view.campaign, view.progress, number) then
      if not view.previews[number] then view.previews[number] = thumbnail(view, number, w, h) end
    else
      locked[number] = true
      if view.lockWidth ~= cell or view.lockHeight ~= previewHeight then
        view.lockedCard = lockedCard(cell, previewHeight)
        view.lockWidth, view.lockHeight = cell, previewHeight
      end
    end
  end
  local owner, scrolling = account.owner(), selector.scrolling(view)
  theme.prepareStars(9)
  -- The clip limits taps. Cards reach past it until the garden and the header
  -- cover them below, so an unchanged page needs no redraw.
  view.clip = { x = 16, y = 64, width = width - 42, height = window }
  view.scrollArea = view.clip
  -- Cards do not overlap. Submit all lock illustrations together so that each
  -- number does not switch the renderer from the canvas to the font and back.
  love.graphics.setColor(1, 1, 1, 1)
  for number in pairs(locked) do
    local x = 16 + (number - 1) % columns * (cell + 8)
    local y = 64 + math.floor((number - 1) / columns) * rowHeight - view.scroll
    theme.drawPicture(view.lockedCard, x, y)
  end
  local labels, active
  for number = first, last do
    local x = 16 + (number - 1) % columns * (cell + 8)
    local y = 64 + math.floor((number - 1) / columns) * rowHeight - view.scroll
    local completed = view.progress.completed[number]
    local cx, bottom = x + cell / 2, y + previewHeight
    if locked[number] then
      if cell > 12 then
        labels = labels or visibleLabels(view, first, last, cell - 12)
        local label = labels[number]
        if not label then
          local value = tostring(number)
          local font = theme.fittedFont(value, labels.width, 21)
          label = { value = value, font = font, offset = (42 - font:getHeight()) / 2 }
          labels[number] = label
        end
        if active ~= label.font then
          active = label.font
          love.graphics.setFont(active)
          theme.color(0xd8cce8)
        end
        love.graphics.printf(label.value, x + 6, bottom + 8 + label.offset, labels.width, "center")
      end
    else
      active = nil
      local trim = completed and 0x98d989 or 0xffce63
      local fill = completed and 0x24463b or 0x5a2c6e
      card(x, y, cell, previewHeight, fill, trim, trim)
      love.graphics.setColor(1, 1, 1, 1)
      theme.drawPicture(view.previews[number], x + 6, y + 6, (cell - 12) / w, previewHeight / h)
      theme.hit(view, x, y, cell, previewHeight + 52, function() view:play(number, true) end, 10, "level-" .. number)
      theme.box(cx - 24, bottom - 5, 48, 24, fill, trim, 10)
      theme.text(tostring(number), cx - 20, bottom - 5, 40, 24, 17, "center", 0xfff4cf, true)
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
  view.clip = nil
  frame.gardenStrip(view, 56, 8)
  frame.gardenStrip(view, height - 16, 16)
  header(view)
  if view.scrollMax > 0 then
    local thumb = math.min(window, math.max(56, window * window / content))
    local top = 64 + view.scroll / view.scrollMax * (window - thumb)
    theme.box(width - 17, top, 6, thumb, 0xe4aa59, nil, 3)
  end
end

return selector
