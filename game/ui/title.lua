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
  theme.box(x, y, 64, 64, theme.primary, nil, 16)
  theme.color(0xfffbef)
  love.graphics.setLineWidth(2)
  for row = 0, 1 do
    for column = 0, 1 do
      love.graphics.rectangle("line", x + 23 + column * 12, y + 23 + row * 12, 6, 6)
    end
  end
  love.graphics.setLineWidth(1)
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

function title.loading(width, height, elapsed)
  local logo = math.min(width * 0.76, height * 1.25, 460)
  local cx, cy = width / 2, height / 2
  theme.color(0x086475)
  love.graphics.rectangle("fill", 0, 0, width, height)
  theme.art("assets/player/shovey-logo.png", cx - logo / 2, cy - logo * 0.24, logo, logo * 0.35)
  local r = logo / 52
  for i, color in ipairs({ 0xffbd43, 0x9ce849, 0x56dfff }) do
    local x = cx + (i - 2) * r * 3.4
    local y = cy + logo * 0.23 - r * math.max(0, math.sin(elapsed * 7 - i * 1.1))
    theme.color(0x053f50)
    love.graphics.circle("fill", x, y + r * 0.26, r)
    theme.color(color)
    love.graphics.circle("fill", x, y, r)
  end
  theme.color(0xffffff)
end

function title.draw(view)
  local width, height = view.width, view.height
  local portrait = height > width
  theme.art("assets/player/shovey" .. (portrait and "-portrait.jpg" or "-landscape.jpg"), 0, 0, width, height, true)
  local logo = width < 600 and width * 0.58 or 360
  theme.art("assets/player/shovey-logo.png", (width - logo) / 2, 120, logo, logo * 0.36)

  local y = math.max(height / 2, height - 196)
  local rowWidth = math.min(width - 48, 348)
  local x = (width - rowWidth) / 2 + 72
  local action = text("shovey_level") .. " " .. view:latestLevel()
  if view.offerControls and not view.playedLevel then action = text("shovey_play") end
  theme.action(view, x, y, rowWidth - 72, 64, action, function() title.activate(view) end, true)
  levelsButton(view, x - 72, y)

  theme.icon(view, 12, 12, 44, shopArt .. "stall.png", function() view:open("shop") end)
  missionsButton(view, 12, 72)
  theme.icon(view, width - 104, 12, 44, shopArt .. "book.png", function() view:open("collectibles") end)
  profile.portrait(view, width - 56, 12)
  theme.art(shopArt .. "coins.png", 60, 14, 24, 24)
  theme.text(tostring(view.coins or 0), 88, 16, 64, 24, 15, "left", 0x1c2a1f)
  if view.now >= (view.dewAt or 0) then
    view.dew, view.dewAt = wallet.dewText(wallet.dewBalance()), view.now + 1
  end
  theme.art(shopArt .. "dew.png", 60, 44, 18, 18)
  theme.text(view.dew, 82, 46, 80, 22, 14, "left", 0x1c2a1f)
end

return title
