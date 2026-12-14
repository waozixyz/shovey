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
  theme.box(x, y, 64, 64, 0x589c3e, nil, 16)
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
  local ready = chest.ready(view.chest, chest.today())
  if ready then theme.rewardGlow(12, 72, 44, 44, view.now) end
  local chestArt = shopArt .. (ready and "chest-open.png" or "chest-closed.png")
  theme.icon(view, 12, 72, 44, chestArt, function() view:open("rewards") end)
  if ready then theme.goldSparkles(12, 72, 44, 44, view.now) end
  theme.icon(view, width - 104, 12, 44, shopArt .. "book.png", function() view:open("collectibles") end)
  profile.portrait(view, width - 56, 12)
  theme.art(shopArt .. "coins.png", 60, 14, 24, 24)
  theme.text(tostring(view.coins or 0), 88, 16, 64, 24, 15, "left")
  if view.now >= (view.dewAt or 0) then
    view.dew, view.dewAt = wallet.dewText(wallet.dewBalance()), view.now + 1
  end
  theme.art(shopArt .. "dew.png", 60, 44, 18, 18)
  theme.text(view.dew, 82, 46, 80, 22, 14, "left")
end

return title
