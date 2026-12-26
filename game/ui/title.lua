local theme = require("./shovey_theme")
local text = require("../i18n/locales").text
local chest = require("../shop/daily_chest")
local wallet = require("../shop/shop_state")
local profile = require("../profile/entity_profile")
local title = {}
local shopArt = "assets/shovey/shop/"

function title.activate(view)
  view:openLatest()
end

local function levelsButton(view, x, y)
  theme.box(x, y + 4, 64, 64, 0x111831, nil, 21)
  theme.box(x, y, 64, 64, 0xffefb8, nil, 21)
  theme.box(x + 3, y + 3, 58, 58, 0x34447b, nil, 18)
  theme.color(0xfffbef)
  for row = 0, 1 do
    for column = 0, 1 do
      love.graphics.rectangle("fill", x + 19 + column * 15, y + 19 + row * 15, 11, 11, 3, 3)
    end
  end
  theme.hit(view, x, y, 64, 64, function() view:open("levels") end, 16, "levels")
end

local function missionsButton(view, x, y)
  local ready = chest.ready(view.chest, chest.today())
  if ready then theme.rewardGlow(x, y, 44, 44, view.now) end
  theme.box(x + 2, y + 5, 40, 39, 0x423620, nil, 8)
  theme.box(x + 3, y + 5, 38, 36, 0xfff1cf, 0x745635, 7)
  theme.box(x + 3, y + 5, 38, 12, 0xda5936, nil, 6)
  for pin = 0, 1 do
    theme.box(x + 11 + pin * 17, y + 1, 5, 10, 0xffd379, 0x745635, 2)
  end
  theme.color(theme.selected)
  love.graphics.setLineWidth(4)
  love.graphics.line(x + 12, y + 27, x + 19, y + 34, x + 32, y + 21)
  love.graphics.setLineWidth(1)
  if ready then theme.goldSparkles(x, y, 44, 44, view.now) end
  theme.hit(view, x, y, 44, 44, function() view:open("rewards") end, 8, "missions")
end

local function scene(width, height, now)
  local portrait = height > width
  theme.art("assets/player/shovey" .. (portrait and "-portrait.jpg" or "-landscape.jpg"), 0, 0, width, height, true)
  -- Small warm lights drift at the edges of the path.
  for i = 1, 12 do
    local phase = now * 0.9 + i * 2.4
    local x = width * ((i * 0.37) % 1) + 6 * math.sin(phase)
    local y = height * (0.35 + (i * 0.13) % 0.48) + 9 * math.cos(phase)
    local glow = 0.55 + 0.4 * math.sin(phase * 1.4)
    theme.color(0xffbc43, glow * 0.22)
    love.graphics.circle("fill", x, y, 5)
    theme.color(0xffef96, glow)
    love.graphics.circle("fill", x, y, 1.8)
  end
  local logo = math.min(width * 0.75, height * 0.65, 460)
  local clearance = width - logo < 120 and 120 or (width - logo < 330 and 72 or 8)
  local top = math.max(clearance, height * 0.21 - logo * 0.18)
  theme.art("assets/player/shovey-logo.png", (width - logo) / 2, top, logo, logo * 0.35)
  return height - 64 - math.min(68, height * (portrait and 0.085 or 0.045))
end

function title.loading(width, height, elapsed)
  local y = scene(width, height, elapsed) + 32
  local cx = width / 2
  theme.box(cx - 54, y - 21, 108, 42, 0x111831, nil, 21, 0.88)
  for i, color in ipairs({ 0xffbd43, 0x9ce849, 0x56dfff }) do
    local x = cx + (i - 2) * 26
    local lift = 7 * math.max(0, math.sin(elapsed * 7 - i * 1.1))
    theme.color(color)
    love.graphics.circle("fill", x, y + 3 - lift, 8)
    theme.color(0xffffff, 0.8)
    love.graphics.circle("fill", x - 2, y - lift, 2)
  end
  theme.color(0xffffff)
end

function title.draw(view)
  local width, height = view.width, view.height
  local y = scene(width, height, view.now)
  local rowWidth = math.min(width - 40, 348)
  local x = (width - rowWidth) / 2 + 72
  local action = text("shovey_level") .. " " .. view:latestLevel()
  if view.offerControls and not view.playedLevel then action = text("shovey_play") end
  local w = rowWidth - 72
  theme.box(x, y + 5, w, 64, 0x542715, nil, 32)
  theme.box(x, y, w, 64, 0xffefb8, nil, 32)
  theme.box(x + 3, y + 3, w - 6, 58, 0xe58620, nil, 29)
  theme.box(x + 3, y + 3, w - 6, 52, 0xffcc4f, nil, 26)
  theme.color(0x533019)
  love.graphics.polygon("fill", x + 24, y + 19, x + 24, y + 41, x + 42, y + 30)
  theme.text(action, x + 46, y - 2, w - 64, 64, 26, "center", 0x442513, true)
  theme.hit(view, x, y, w, 64, function() title.activate(view) end, 32, action)
  levelsButton(view, x - 72, y)

  theme.box(16, 12, 144, 56, 0x101832, nil, 20, 0.8)
  theme.icon(view, 12, 12, 44, shopArt .. "stall.png", function() view:open("shop") end, true)
  missionsButton(view, 12, 72)
  theme.icon(view, width - 104, 12, 44, shopArt .. "book.png", function() view:open("collectibles") end, true)
  profile.portrait(view, width - 56, 12)
  theme.art(shopArt .. "coins.png", 60, 14, 24, 24)
  theme.text(tostring(view.coins or 0), 88, 16, 64, 24, 15, "left", 0xfff6dc)
  if view.now >= (view.dewAt or 0) then
    view.dew, view.dewAt = wallet.dewText(wallet.dewBalance()), view.now + 1
  end
  theme.art(shopArt .. "dew.png", 63, 42, 18, 18)
  theme.text(view.dew, 88, 41, 68, 22, 14, "left", 0xfff6dc)
end

return title
