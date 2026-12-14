local chest = require("./daily_chest")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local track = {}
local art = "assets/shovey/shop/"

local function check(x, y)
  theme.color(theme.base)
  love.graphics.circle("fill", x, y, 13)
  theme.color(theme.selected)
  love.graphics.circle("fill", x, y, 11)
  theme.color(theme.selectedText)
  love.graphics.setLineWidth(3)
  love.graphics.line(x - 6, y, x - 2, y + 4, x + 6, y - 5)
  love.graphics.setLineWidth(1)
end

local function coins(value, cx, cy, size)
  local label = tostring(value)
  local width = theme.font(size):getWidth(label)
  local icon = size + 4
  local x = math.floor(cx - (icon + 4 + width) / 2)
  theme.art(art .. "coins.png", x, cy - icon / 2, icon, icon)
  theme.text(label, x + icon + 4, cy - 14, width + 2, 28, size, "left")
end

local function tile(view, index, claimed, current, x, y, w, h, banner)
  local bonus = index == #chest.prizes
  local fill = current and 0xffedb6 or (claimed and 0xe1ecda or (bonus and 0xffedc8 or theme.base))
  local edge = current and theme.selected or (claimed and 0x88a17b or (bonus and 0xc28d32 or theme.border))
  local rim = current and 2 or 1
  theme.box(x, y, w, h + 3, edge, nil, 14)
  theme.box(x + rim, y + rim, w - rim * 2, h - rim * 2, fill, nil, 14 - rim)

  local label = string.format(text("shovey_shop_day"), index)
  local size = math.floor(math.min(w - 12, h - 62))
  local cx, cy = x + w / 2, y + h / 2 - 2
  local labelX, labelY, labelWidth = x + 4, y + 3, w - 8
  local priceX, priceY = cx, y + h - 18
  if banner then
    size, cx, cy = h - 10, x + w * 0.35, y + h / 2
    labelX, labelY, labelWidth = x + w / 2, cy - 32, w * 0.35
    priceX, priceY = labelX + labelWidth / 2, cy + 14
  end
  if current then theme.box(labelX, labelY, labelWidth, 24, theme.selected, nil, 11) end
  theme.text(label, labelX + 2, labelY, labelWidth - 4, 24, 15, "center", current and theme.selectedText or nil, true)
  local left, top = math.floor(cx - size / 2), math.floor(cy - size / 2)
  if current then
    local glow = size * 0.72
    theme.rewardGlow(cx - glow / 2, cy - glow / 2, glow, glow, view.now)
  end
  theme.art(art .. (current and "chest-open.png" or "chest-closed.png"), left, top, size, size,
    false, claimed and 0xbacbb9 or nil)
  if current then theme.goldSparkles(left, top, size, size, view.now) end
  if claimed then check(math.min(x + w - 14, left + size - 2), top + size - 8) end
  coins(chest.prizes[index], priceX, priceY, bonus and w >= 76 and 18 or 16)
end

function track.draw(view, headerHeight, claim)
  local now, plan = os.time(), view.chest
  local today = chest.today(now)
  local day, ready = chest.day(plan, today), chest.ready(plan, today)
  local collected = plan and plan.last == today and plan.days > 0
  local completed = collected and day or (ready and day - 1 or 0)
  local wide = view.width >= 480 and view.width > view.height
  local width = math.min(view.width - 24, wide and 900 or 460)
  local gap = wide and width < 500 and 5 or 8
  local columns = wide and #chest.prizes or 3
  local cell = math.floor((width - gap * (columns - 1)) / columns)
  width = cell * columns + gap * (columns - 1)
  local height = view.height - headerHeight - 8
  if height <= 0 then return end
  local row = wide and math.min(190, height - 110) or math.floor((height - 110 - 2 * gap) / 2.75)
  row = math.max(100, math.min(row, cell + 40))
  local banner = math.floor(row * 0.75)
  local grid = wide and row or 2 * (row + gap) + banner
  local content = grid + 110
  local x = math.floor((view.width - width) / 2)
  view.scrollMax = math.max(0, content - height)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, 0, headerHeight, view.width, height)
  local y = headerHeight + math.floor(math.max(0, height - content) / 2) - view.scroll
  if ready and view.chestFailedDay == today then
    theme.text(text("shovey_shop_chest_failed"), x, y, width, 42, 15, "center", theme.danger, true)
  elseif ready or collected then
    local label = text("shovey_shop_today")
    local labelWidth = math.min(width * 0.28, theme.font(16):getWidth(label) + 2)
    theme.text(label, x, y, labelWidth, 42, 16, "left", theme.selected, true)
    coins(chest.prizes[day], x + labelWidth + 34, y + 21, 17)
    if ready or chest.ready(plan, today + 1) then
      local seconds = 86400 - now % 86400
      local clock = string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
      local offset = labelWidth + 72
      theme.text(string.format(text("shovey_shop_reset"), clock), x + offset, y, width - offset, 42, 15, "right", nil, true)
    end
  end
  y = y + 42
  for index in ipairs(chest.prizes) do
    local last = not wide and index == #chest.prizes
    local left = x + (index - 1) % columns * (cell + gap)
    local top = y + math.floor((index - 1) / columns) * (row + gap)
    tile(view, index, index <= completed, ready and index == day, left, top, last and width or cell,
      last and banner or row, last)
  end
  local button = math.min(340, width - 4)
  local left, top = (view.width - button) / 2, y + grid + 14
  if ready then
    theme.action(view, left, top, button, 46, text("shovey_shop_claim"), function() claim(view) end, true)
  else
    theme.text(text(collected and "shovey_shop_claimed" or "shovey_shop_chest_unavailable"), left, top, button, 46,
      19, "center", collected and theme.selected or theme.textColor, true)
  end
  theme.unclip(view)
end

return track
