local chest = require("./daily_chest")
local wallet = require("./shop_state")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local track = {}
local coins = "assets/shovey/shop/coins.png"
local hint = "assets/shovey/controls/hint.png"

local art = "assets/shovey/shop/"
local cream = 0xfff3ce

local function check(x, y)
  love.graphics.setLineWidth(8)
  theme.color(0x244025)
  love.graphics.line(x - 10, y, x - 3, y + 7, x + 11, y - 10)
  love.graphics.setLineWidth(5)
  theme.color(0x98ef50)
  love.graphics.line(x - 10, y, x - 3, y + 7, x + 11, y - 10)
  love.graphics.setLineWidth(1)
end

local function reward(path, label, x, y, w, h, active, now)
  local size = math.floor(math.min(w - 3, h - 23, 78))
  local left, top = x + (w - size) / 2, y + (h - size - 22) / 2
  if active then theme.rewardGlow(left, top, size, size, now) end
  theme.art(path, left, top, size, size)
  if active then theme.goldSparkles(left, top, size, size, now) end
  theme.text(tostring(label), x, top + size, w, 22, 17, "center", nil, true)
end

local function tile(view, index, claimed, current, x, y, w, h, skin)
  local bonus = index == 7
  local fill = current and 0xffedab or (claimed and 0xb59a78 or (bonus and 0xffdfa0 or 0xf7ddb5))
  local edge = current and 0xffbc39 or 0x84502f
  local rim = current and 3 or 1
  theme.box(x, y, w, h + 2, edge, nil, 7)
  theme.box(x + rim, y + rim, w - rim * 2, h - rim * 2, fill, nil, 7 - rim)
  local head = math.min(28, math.floor(h * 0.26))
  if current then theme.box(x + 4, y + 4, w - 8, head, 0x763594, nil, 4) end
  theme.text(string.format(text("shovey_shop_day"), index), x + 5, y + 4, w - 10, head, 16,
    "center", current and cream or 0x482920, true)
  local count = skin and 3 or (chest.hints[index] > 0 and 2 or 1)
  local span = math.min((w - 10) / count, h - 4)
  local left, top = x + (w - span * count) / 2, y + head + 5
  local height = h - head - 8
  reward(coins, chest.prizes[index], left, top, span, height, current, view.now)
  if chest.hints[index] > 0 then
    reward(hint, chest.hints[index], left + span, top, span, height, current, view.now)
  end
  if skin then
    reward("assets/shovey/sprites/skin-" .. skin .. "-player-down.png", text("shovey_shop_skin_" .. wallet.names[skin]),
      left + span * 2, top, span, height, current, view.now)
  end
  if claimed then check(x + w - 13, y + h - 12) end
end

local function balance(path, value, x, width)
  theme.box(x, 12, width, 32, 0x0b0818, nil, 16, 0.9)
  theme.art(path, x, 10, 36, 36)
  theme.text(tostring(value), x + 36, 12, width - 42, 32, 17, "center", cream, true)
end

local function backdrop(view, signedIn)
  local w, h = view.width, view.height
  theme.art("assets/player/shovey" .. (h > w and "-portrait.jpg" or "-landscape.jpg"), 0, 0, w, h, true)
  theme.box(0, 0, w, h, 0x0e0920, nil, nil, 0.83)
  local profileX = w - (signedIn and 100 or 52)
  local span = math.min(118, (profileX - 24) / 2)
  balance(coins, view.coins, 8, span)
  balance(hint, wallet.hintBank(), 16 + span, span)
  theme.icon(view, profileX, 6, 44, art .. "profile.png", function() view:open("profile") end, true)
  if signedIn then
    theme.icon(view, w - 52, 6, 44, art .. "trophy.png", function() view:open("profile", "leaderboard") end, true)
  end
end

local function board(view, x, y, w, h)
  local image = theme.image(art .. "missions.png")
  theme.color(0xffffff)
  love.graphics.draw(image, x, y, 0, w / image:getWidth(), h / image:getHeight())
  local cy = y + h * 0.09
  theme.text(text("shovey_shop_chest"), x + w * 0.28, cy - 22, w * 0.44, 44, math.min(30, w * 0.063), "center", 0xffffff, true)
  local cx = x + w * 0.875
  theme.box(cx - 19, cy - 17, 38, 38, 0x681f24, nil, 8)
  theme.box(cx - 19, cy - 20, 38, 38, 0xdb3842, 0x581d20, 8)
  theme.color(0xfff7e9)
  love.graphics.setLineWidth(5)
  love.graphics.line(cx - 9, cy - 10, cx + 9, cy + 8)
  love.graphics.line(cx + 9, cy - 10, cx - 9, cy + 8)
  love.graphics.setLineWidth(1)
  theme.hit(view, cx - 22, cy - 22, 44, 44, function() view:back() end, 8, "assets/shovey/controls/back.png")
end

local function streak(x, y, width, completed)
  local label = width * 0.23
  theme.text(text("shovey_shop_login"), x, y, label, 40, 16, "center", cream, true)
  local step = (width - label) / 7
  local size = math.min(step, 40)
  local start = x + label
  theme.box(start, y + 14, step * 7, 12, 0x190e21, nil, 6)
  if completed > 0 then theme.box(start, y + 16, step * completed, 8, 0xef4d79, nil, 4) end
  for i = 1, 7 do
    local path = i <= completed and "chest-open.png" or "chest-closed.png"
    theme.art(art .. path, start + step * (i - 0.5) - size / 2, y + 20 - size / 2, size, size)
  end
end

function track.draw(view, signedIn, claim)
  backdrop(view, signedIn)
  local now, plan = os.time(), view.chest
  local today = chest.today(now)
  local day, ready = chest.day(plan, today), chest.ready(plan, today)
  local collected = plan and plan.last == today and plan.days > 0
  local completed = collected and day or (ready and day - 1 or 0)
  local available = math.max(0, view.height - 56)
  local h = math.max(440, math.min(750, available, view.width * 1.6))
  local w = math.min(view.width, 570, h * 1.06)
  view.scrollMax = math.max(0, h - available)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, 0, 56, view.width, available)
  local top = 56 + math.max(0, (available - h) / 2) - view.scroll
  board(view, (view.width - w) / 2, top, w, h)
  local width, gap = w * 0.77, 5
  local x, y = (view.width - width) / 2, top + h * 0.19 + 42
  streak(x, y - 42, width, completed)
  local cell = (width - gap * 2) / 3
  local row = (top + h * 0.89 - 36 - y - gap * 2) / 3
  for index = 1, 7 do
    local tx = x + (index - 1) % 3 * (cell + gap)
    local ty = y + math.floor((index - 1) / 3) * (row + gap)
    tile(view, index, index <= completed, ready and index == day, tx, ty, index == 7 and width or cell, row,
      index == 7 and chest.skin(plan, collected))
  end
  local left, controls = x, width
  local buttonY = top + h * 0.94 - 23
  top = top + h * 0.89 - 37
  if ready and view.chestFailedDay == today then
    theme.text(text("shovey_shop_chest_failed"), left, top, controls, 38, 15, "center", 0xffb9ac, true)
  elseif ready or (collected and chest.ready(plan, today + 1)) then
    local seconds = 86400 - now % 86400
    local clock = string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    theme.text(string.format(text("shovey_shop_reset"), clock), left, top, controls, 38, 16, "center", cream, true)
  end
  local button = math.min(260, controls - 4)
  left, top = left + (controls - button) / 2, buttonY
  if ready then
    theme.action(view, left, top, button, 46, text("shovey_shop_claim"), function() claim(view, today, day) end, true)
  else
    theme.box(left, top + 2, button, 42, 0x321b22, nil, 18, 0.9)
    theme.text(text(collected and "shovey_shop_claimed" or "shovey_shop_chest_unavailable"), left, top, button, 46,
      19, "center", collected and 0xb5f990 or cream, true)
  end
  theme.unclip(view)
end

return track
