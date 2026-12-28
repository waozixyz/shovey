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

local function drawActions(w)
  theme.box(72, 5, w, 64, 0x542715, nil, 32)
  theme.box(72, 0, w, 64, 0xffefb8, nil, 32)
  theme.box(75, 3, w - 6, 58, 0xe58620, nil, 29)
  theme.box(75, 3, w - 6, 52, 0xffcc4f, nil, 26)
  theme.color(0x533019)
  love.graphics.polygon("fill", 96, 19, 96, 41, 114, 30)

  theme.box(0, 4, 64, 64, 0x111831, nil, 21)
  theme.box(0, 0, 64, 64, 0xffefb8, nil, 21)
  theme.box(3, 3, 58, 58, 0x34447b, nil, 18)
  theme.color(0xfffbef)
  for row = 0, 1 do
    for column = 0, 1 do
      love.graphics.rectangle("fill", 19 + column * 15, 19 + row * 15, 11, 11, 3, 3)
    end
  end
end

local function missionsButton(view, x, y)
  local ready = chest.ready(view.chest, chest.today())
  if ready then theme.rewardGlow(x, y, 44, 44, view.now) end
  theme.toolFrame(view, x, y)
  theme.art(shopArt .. "check-in.png", x + 3, y + 1, 38, 38)
  if ready then theme.goldSparkles(x, y, 44, 44, view.now) end
  theme.hit(view, x, y, 44, 44, function() view:open("rewards") end, 8, "missions")
end

function title.background(width, height)
  return "assets/player/shovey" .. (height > width and "-portrait.jpg" or "-landscape.jpg")
end

local function scene(width, height, now)
  local portrait = height > width
  theme.art(title.background(width, height), 0, 0, width, height, true)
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

function title.loading(width, height, elapsed, progress)
  -- Use only the small player portrait on first paint, before decoding the garden.
  local cx, cy = width / 2, height / 2 - 34
  theme.box(0, 0, width, height, 0x10192f)
  for i = 1, 5 do
    theme.color(0x4288ae, 0.045)
    love.graphics.circle("fill", cx, cy, 110 - 11 * i + 3 * math.sin(elapsed * 3))
  end
  theme.art(shopArt .. "profile-96.png", cx - 48, cy - 48, 96, 96)
  theme.text("Shovey", 0, cy + 58, width, 36, 26, "center", 0xfff6d9)
  local span = math.min(196, width * 0.6)
  local x, y = cx - span / 2, cy + 112
  theme.box(x, y, span, 7, 0x324766, nil, 4)
  if progress == 0 then
    -- Waiting for local storage has no measurable completion fraction.
    theme.box(x + (span - 40) * (1 - math.cos(elapsed * 5)) / 2, y, 40, 7, 0x75e4cb, nil, 4)
  else
    theme.box(x, y, span * progress, 7, 0x75e4cb, nil, 4)
  end
  theme.color(0xffffff)
end

local function shortcut(view, x, y, icon, page)
  local path = shopArt .. icon .. ".png"
  theme.toolFrame(view, x, y)
  theme.art(path, x + 3, y + 1, 38, 38)
  theme.hit(view, x, y, 44, 44, function() view:open(page) end, 13, path)
end

function title.draw(view)
  local width, height = view.width, view.height
  local y = scene(width, height, view.now)
  local rowWidth = math.min(width - 40, 348)
  local x = (width - rowWidth) / 2 + 72
  local action = view.offerControls and not view.playedLevel and text("shovey_play")
    or text("shovey_level") .. " " .. view:latestLevel()
  local w = rowWidth - 72
  if view.actionWidth ~= rowWidth then
    local frame = theme.picture(math.max(1, math.ceil(rowWidth)), 69, function() drawActions(w) end)
    view.actionWidth, view.actionFrame = rowWidth, frame
  end
  theme.color(0xffffff)
  theme.drawPicture(view.actionFrame, x - 72, y)
  theme.text(action, x + 46, y - 2, w - 64, 64, 26, "center", 0x442513, true)
  theme.hit(view, x, y, w, 64, function() title.activate(view) end, 32, action)
  theme.hit(view, x - 72, y, 64, 64, function() view:open("levels") end, 16, "levels")

  profile.portrait(view, 12, 12)
  shortcut(view, 64, 12, "trophy", "achievements")
  shortcut(view, 12, 72, "book", "collectibles")
  local shopX = width - 56
  shortcut(view, shopX, 12, "stall", "shop")
  missionsButton(view, shopX, 72)
  if view.now >= (view.dewAt or 0) then
    view.dew, view.dewAt = wallet.dewText(wallet.dewBalance()), view.now + 1
  end
  local narrow = width < 390
  local span = narrow and 104 or 100
  local function balance(icon, value, left, top)
    local h = narrow and 28 or 36
    theme.hit(view, left, narrow and top or top - 4, span, narrow and 30 or 44, function()
      if icon == "coins" then
        view.shopTab = "coins"
        view:open("shop")
      else
        view:open("profile", "buy-dew")
      end
    end, 12, "balance-" .. icon)
    theme.box(left, top, span, h, 0x14152e, 0xbb814b, h / 2, 0.95)
    theme.art(shopArt .. icon .. ".png", left, top - 1, h + 2, h + 2)
    theme.text(tostring(value), left + h, top, span - h - 5, h, 16, "center", 0xfff6dc, true)
  end
  local right = shopX - 8 - span
  balance("coins", view.coins or 0, narrow and right or right - span - 6, narrow and 6 or 16)
  balance("dew", view.dew, right, narrow and 38 or 16)
end

return title
