local chest = require("./daily_chest")
local wallet = require("./shop_state")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local track = {}
local coins = "assets/shovey/shop/coins.png"
local hint = "assets/shovey/controls/hint.png"

local function check(x, y)
  theme.color(theme.base)
  love.graphics.circle("fill", x, y, 11)
  theme.color(theme.selected)
  love.graphics.circle("fill", x, y, 9)
  theme.color(theme.selectedText)
  love.graphics.setLineWidth(3)
  love.graphics.line(x - 5, y, x - 2, y + 3, x + 5, y - 4)
  love.graphics.setLineWidth(1)
end

local function reward(path, label, x, y, w, h, active, claimed, now)
  local size = math.floor(math.min(w - 3, h - 23, 78))
  local left, top = x + (w - size) / 2, y + (h - size - 22) / 2
  if active or claimed then theme.rewardGlow(left, top, size, size, now) end
  theme.art(path, left, top, size, size)
  if active then theme.goldSparkles(left, top, size, size, now) end
  theme.text(tostring(label), x, top + size, w, 22, 17, "center", nil, true)
end

local function tile(view, index, claimed, current, x, y, w, h, skin)
  local bonus = index == 7
  local fill = current and 0xffeeb6 or (claimed and 0xe0ebd7 or (bonus and 0xffedc8 or theme.base))
  local edge = current and theme.selected or (claimed and 0x88a17b or (bonus and 0xc28d32 or theme.border))
  local rim = current and 2 or 1
  theme.box(x, y, w, h + 2, edge, nil, 13)
  theme.box(x + rim, y + rim, w - rim * 2, h - rim * 2, fill, nil, 13 - rim)
  local head = math.min(28, math.floor(h * 0.26))
  if current then theme.box(x + 4, y + 4, w - 8, head, theme.selected, nil, 9) end
  theme.text(string.format(text("shovey_shop_day"), index), x + 5, y + 4, w - 10, head, 16,
    "center", current and theme.selectedText or nil, true)
  local count = skin and 3 or (chest.hints[index] > 0 and 2 or 1)
  local span = math.min((w - 10) / count, h - 4)
  local left, top = x + (w - span * count) / 2, y + head + 5
  local height = h - head - 8
  reward(coins, chest.prizes[index], left, top, span, height, current, claimed, view.now)
  if chest.hints[index] > 0 then
    reward(hint, chest.hints[index], left + span, top, span, height, current, claimed, view.now)
  end
  if skin then
    reward("assets/shovey/sprites/skin-" .. skin .. "-player-down.png", text("shovey_shop_skin_" .. wallet.names[skin]),
      left + span * 2, top, span, height, current, claimed, view.now)
  end
  if claimed then check(x + w - 11, y + h - 10) end
end

function track.draw(view, headerHeight, claim)
  local now, plan = os.time(), view.chest
  local today = chest.today(now)
  local day, ready = chest.day(plan, today), chest.ready(plan, today)
  local collected = plan and plan.last == today and plan.days > 0
  local completed = collected and day or (ready and day - 1 or 0)
  local height = view.height - headerHeight - 12
  if height <= 0 then return end
  local side = view.width >= 520 and view.width > view.height
  local gap = 8
  local room = view.width - 24
  local panel = side and math.min(270, math.floor(room * 0.38)) or 0
  local cell = math.floor(math.min(150, (room - 2 * gap - panel - (side and 20 or 0)) / 3,
    math.max(80, (height - 2 * gap - (side and 0 or 148)) / 3)))
  local width = cell * 3 + 2 * gap
  local content = width + (side and 0 or 148)
  local x = math.floor((view.width - width - panel - (side and 20 or 0)) / 2)
  view.scrollMax = math.max(0, content - height)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, 0, headerHeight + 4, view.width, height + 4)
  local y = headerHeight + 6 + math.floor(math.max(0, height - content) / 2) - view.scroll
  local left = side and x + width + 20 or x
  local top = side and y + math.floor((width - 148) / 2) or y
  local controls = side and panel or width
  local category = math.min(controls, math.max(120, theme.font(18):getWidth(text("shovey_shop_login")) + 40))
  theme.box(left + (controls - category) / 2, top + 2, category, 34, theme.selected, nil, 17)
  theme.text(text("shovey_shop_login"), left + 6, top + 2, controls - 12, 34, 18, "center", theme.selectedText, true)
  if not side then y = y + 48 end
  for index = 1, 7 do
    local tx = x + (index - 1) % 3 * (cell + gap)
    local ty = y + math.floor((index - 1) / 3) * (cell + gap)
    tile(view, index, index <= completed, ready and index == day, tx, ty, index == 7 and width or cell, cell,
      index == 7 and chest.skin(plan, collected))
  end
  top = side and top + 48 or y + width
  if ready and view.chestFailedDay == today then
    theme.text(text("shovey_shop_chest_failed"), left, top, controls, 42, 15, "center", theme.danger, true)
  elseif ready or (collected and chest.ready(plan, today + 1)) then
    local seconds = 86400 - now % 86400
    local clock = string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    theme.text(string.format(text("shovey_shop_reset"), clock), left, top, controls, 42, 16, "center", nil, true)
  end
  local button = math.min(340, controls - 4)
  left, top = left + (controls - button) / 2, top + 44
  if ready then
    theme.action(view, left, top, button, 46, text("shovey_shop_claim"), function() claim(view, today, day) end, true)
  else
    theme.text(text(collected and "shovey_shop_claimed" or "shovey_shop_chest_unavailable"), left, top, button, 46,
      19, "center", collected and theme.selected or theme.textColor, true)
  end
  theme.unclip(view)
end

return track
