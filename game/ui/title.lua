local theme = require("./shovey_theme")
local text = require("../i18n/locales").text
local chest = require("../shop/daily_chest")
local profile = require("../profile/entity_profile")
local title = {}

-- Island's cover shows only when this build carries Island and its pictures.
local function coverList(view)
  return view.islandApp and view.islandApp.available() and { "shovey", "shovey-island", "shovey-editor" } or
    { "shovey", "shovey-editor" }
end
local shopArt = "assets/shovey/shop/"

function title.select(view, delta)
  local nextCover = math.max(1, math.min(#coverList(view), view.cover + delta))
  if nextCover ~= view.cover then
    view:invalidateControls()
    view.cover = nextCover
    view.coverFrom = view.coverPosition
    view.coverAt = view.now
  end
end

function title.activate(view)
  if view.cover == 1 then
    view:openLatest()
  elseif coverList(view)[view.cover] == "shovey-island" then
    view.islandApp.activate(view)
  else
    view:open("editor")
  end
end

local function arrow(view, x, y, right)
  theme.color(0xfff7e5)
  love.graphics.circle("fill", x + 24, y + 24, 24)
  local middle = x + 24
  local offset = right and 4 or -4
  theme.color(0x283b2c)
  love.graphics.setLineWidth(2)
  love.graphics.line(middle - offset, y + 17, middle + offset, y + 24, middle - offset, y + 31)
  love.graphics.setLineWidth(1)
  theme.hit(view, x, y, 48, 48, function() title.select(view, right and 1 or -1) end, 24, right and "next-cover" or "previous-cover")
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
  local started = math.min((view.now - view.coverAt) / 0.26, 1)
  view.coverPosition = view.cover + (view.coverFrom - view.cover) * (1 - started) ^ 3
  for index, cover in ipairs(coverList(view)) do
    local left = (index - view.coverPosition) * width
    if left > -width and left < width then
      love.graphics.setScissor(math.max(0, left), 0, math.min(left + width, width) - math.max(0, left), height)
      theme.art("assets/player/" .. cover .. (portrait and "-portrait.jpg" or "-landscape.jpg"), left, 0, width, height, true)
      local logo = width < 600 and width * 0.58 or 360
      theme.art("assets/player/" .. cover .. "-logo.png", left + (width - logo) / 2, 120, logo, logo * 0.36)
      love.graphics.setScissor()
    end
  end

  local y = math.max(height / 2, height - 196)
  local classic = view.cover == 1
  local island = coverList(view)[view.cover] == "shovey-island" and view.islandApp
  local rowWidth = math.min(width - 48, 348)
  local actionWidth = classic and rowWidth - 72 or math.min(width - 64, 280)
  local x = classic and (width - rowWidth) / 2 + 72 or (width - actionWidth) / 2
  local action = classic and text("shovey_level") .. " " .. view:latestLevel() or
    (island and island.label() or text("shovey_open"))
  if classic and view.offerControls and not view.playedLevel then action = text("shovey_play") end
  theme.action(view, x, y, actionWidth, 64, action, function() title.activate(view) end, true)
  if island then
    local offer, notice = island.offer(), island.notice(view.now)
    if offer then
      theme.box(x + actionWidth - 105, y - 16, 96, 25, 0xffdd84, nil, 8)
      theme.text(offer, x + actionWidth - 105, y - 16, 96, 25, 13, "center", theme.textColor, true)
    end
    if notice ~= "" then theme.text(notice, 16, y - 50, width - 32, 28, 15, "center", 0xffffff) end
  end
  if classic then
    levelsButton(view, x - 72, y)
  end
  if view.cover > 1 then
    arrow(view, 12, height / 2 - 24, false)
  end
  if view.cover < #coverList(view) then
    arrow(view, width - 60, height / 2 - 24, true)
  end
  local dotsWidth = (#coverList(view) - 1) * 16 + 22
  local dotsX = (width - dotsWidth) / 2
  theme.box(dotsX - 10, y + 78, dotsWidth + 20, 24, 0x18311c, nil, 12, 0.71)
  for index = 1, #coverList(view) do
    local current = index == view.cover
    local dot = current and 22 or 8
    theme.box(dotsX, y + 86, dot, 8, current and 0xffedb5 or 0xffffff, nil, 4, current and 1 or 0.53)
    dotsX = dotsX + dot + 8
  end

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
end

return title
