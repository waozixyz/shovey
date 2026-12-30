local theme = require("./shovey_theme")
local text = require("../i18n/locales").text
local chest = require("../shop/daily_chest")
local wallet = require("../shop/shop_state")
local profile = require("../profile/entity_profile")
local title = {}
local FADE_SECONDS = 0.25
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

local checkIn = shopArt .. "check-in.png"
local function missionsIcon(view, x, y)
  theme.toolFrame(view, x, y)
  theme.art(checkIn, x + 3, y + 1, 38, 38)
end

function title.background(width, height)
  return height > width and "assets/player/shovey-portrait.jpg" or "assets/player/shovey-landscape.jpg"
end

-- Where each light drifts, as parts of the window, and its place in the cycle.
local lights = {}
for i = 1, 12 do lights[i] = { (i * 0.37) % 1, 0.35 + (i * 0.13) % 0.48, i * 2.4 } end

local function drawLogo(width, height)
  local logo = math.min(width * 0.75, height * 0.65, 460)
  local clearance = width - logo < 120 and 120 or (width - logo < 330 and 72 or 8)
  local top = math.max(clearance, height * 0.21 - logo * 0.18)
  theme.art("assets/player/shovey-logo.png", (width - logo) / 2, top, logo, logo * 0.35)
end

local function scene(width, height, now)
  local portrait = height > width
  theme.art(title.background(width, height), 0, 0, width, height, true)
  -- Small warm lights drift at the edges of the path.
  local graphics, sin, cos = love.graphics, math.sin, math.cos
  local setColor, circle, turn = graphics.setColor, graphics.circle, now * 0.9
  for i = 1, 12 do
    local light = lights[i]
    local phase = turn + light[3]
    local x = width * light[1] + 6 * sin(phase)
    local y = height * light[2] + 9 * cos(phase)
    local glow = 0.55 + 0.4 * sin(phase * 1.4)
    setColor(1, 188 / 255, 67 / 255, glow * 0.22)
    circle("fill", x, y, 5)
    setColor(1, 239 / 255, 150 / 255, glow)
    circle("fill", x, y, 1.8)
  end
  drawLogo(width, height)
  return height - 64 - math.min(68, height * (portrait and 0.085 or 0.045))
end

local function loadingBar(width, height, progress, shade)
  local span = math.min(280, width * 0.7)
  local x, y = (width - span) / 2, height * 0.88 - 6
  theme.box(x, y, span, 6, 0xffffff, nil, 3, 0.25 * shade)
  if progress > 0 then theme.box(x, y, span * progress, 6, 0x58c467, nil, 3, shade) end
  theme.color(0xffffff)
end

-- The title's own picture with a bar, so that starting only adds the buttons.
-- The web page shows it too while the game downloads, for the first 70 % of the
-- bar. Keep it the same as #loading in site/index.html. SHADE fades it in from
-- the night color of the page and of Android's start window.
function title.loading(width, height, progress, shade)
  theme.art(title.background(width, height), 0, 0, width, height, true)
  drawLogo(width, height)
  loadingBar(width, height, progress, 1)
  if shade < 1 then theme.box(0, 0, width, height, 0x10192f, nil, nil, 1 - shade) end
end

function title.miniLoading(width, height, elapsed, progress)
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

-- Everything that only changes with the player's progress and wallet.
local function buttons(view, width, y, action)
  local rowWidth = math.min(width - 40, 348)
  local x = (width - rowWidth) / 2 + 72
  local w = rowWidth - 72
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
  missionsIcon(view, shopX, 72)
  theme.hit(view, shopX, 72, 44, 44, function() view:open("rewards") end, 8, "missions")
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

-- One picture the size of the window keeps every edge and letter on the same
-- pixels as before. Only its two used parts are drawn.
local function paintButtons(view, width, height, y, action)
  local kept = view.titleButtons
  if kept and (kept.width ~= width or kept.height ~= height or kept.dpi ~= love.graphics.getDPIScale()) then
    kept.image:release()
    kept = nil
  end
  if not kept then
    local image = love.graphics.newCanvas(width, height)
    local dpi, bottom = image:getDPIScale(), math.floor(y)
    kept = { width = width, height = height, dpi = love.graphics.getDPIScale(), image = image, bottom = bottom,
      top = love.graphics.newQuad(0, 0, width * dpi, 120 * dpi, image),
      row = love.graphics.newQuad(0, bottom * dpi, width * dpi, 70 * dpi, image) }
    view.titleButtons = kept
  end
  local targets = view.targets
  view.targets = {}
  kept.image:renderTo(function()
    love.graphics.clear(0, 0, 0, 0)
    buttons(view, width, y, action)
  end)
  kept.targets, view.targets = view.targets, targets
  return kept
end

function title.readDew(view)
  view.dew, view.dewAt = wallet.dewText(wallet.dewBalance()), view.now + 1
end

function title.draw(view)
  local width, height = view.width, view.height
  local y = scene(width, height, view.now)
  local level = not (view.offerControls and not view.playedLevel) and view:latestLevel()
  local label = text(level and "shovey_level" or "shovey_play")
  local rowWidth = math.min(width - 40, 348)
  if view.actionWidth ~= rowWidth then
    local frame = theme.picture(math.max(1, math.ceil(rowWidth)), 69, function() drawActions(rowWidth - 72) end)
    view.actionWidth, view.actionFrame = rowWidth, frame
  end
  if not view.dew or (not view.web and view.now >= view.dewAt) then title.readDew(view) end
  local ready = chest.ready(view.chest, chest.today())
  -- After starting, the buttons fade in where the bar was. The first picture
  -- paints them all, so its long frame counts as a short one.
  local shade = view.titleShade
  if shade then
    shade = math.min(1, shade + math.min(view.now - view.titleAt, 1 / 30) / FADE_SECONDS)
    view.titleShade, view.titleAt = shade < 1 and shade or nil, view.now
    if shade < 1 then loadingBar(width, height, 1, 1 - shade) end
  else shade = 1 end
  if not love.graphics.newCanvas then
    buttons(view, width, y, level and label .. " " .. level or label)
  else
    local kept = view.titleButtons
    if not kept or kept.level ~= level or kept.label ~= label or kept.coins ~= view.coins or kept.dew ~= view.dew or
        kept.skin ~= view.skin or kept.width ~= width or kept.height ~= height or
        kept.dpi ~= love.graphics.getDPIScale() then
      kept = paintButtons(view, width, height, y, level and label .. " " .. level or label)
      kept.level, kept.label, kept.coins = level, label, view.coins
      kept.dew, kept.skin = view.dew, view.skin
    end
    love.graphics.setColor(shade, shade, shade, shade)
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.draw(kept.image, kept.top, 0, 0)
    love.graphics.draw(kept.image, kept.row, 0, kept.bottom)
    love.graphics.setBlendMode("alpha")
    for index, target in ipairs(kept.targets) do view.targets[index] = target end
  end
  if ready and shade == 1 then
    local x = width - 56
    theme.rewardGlow(x, 72, 44, 44, view.now)
    missionsIcon(view, x, 72)
    theme.goldSparkles(x, 72, 44, 44, view.now)
  end
end

return title
