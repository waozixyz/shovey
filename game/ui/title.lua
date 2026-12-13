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

-- The covers follow a horizontal drag from its first frame, including one
-- that starts on a button or interrupts the previous settle.
function title.drag(view, pointer, x, y)
  local now = love.timer.getTime()
  if not pointer.paging then
    local dx = x - pointer.x
    if math.abs(dx) < 8 or math.abs(dx) <= math.abs(y - pointer.y) then return end
    pointer.paging, pointer.scrolled = true, true
    pointer.pageFrom, pointer.grabX = view.coverPosition, x
    pointer.sampleAt, pointer.sampleX = pointer.at or now, pointer.x
    pointer.speed = 0
  end
  local elapsed = now - pointer.sampleAt
  if elapsed >= 0.008 then
    local speed = (x - pointer.sampleX) / elapsed
    pointer.speed = pointer.speed * 0.4 + speed * 0.6
    pointer.sampleAt, pointer.sampleX = now, x
  end
  local count = #coverList(view)
  local position = pointer.pageFrom - (x - pointer.grabX) / view.width
  -- Past the first and last cover the picture gives way at a third of the drag.
  if position < 1 then position = 1 - (1 - position) / 3 end
  if position > count then position = count + (position - count) / 3 end
  view.coverPosition = position
end

-- A quick flick or a drag of 48 units turns the page; flicking back keeps it.
function title.release(view, pointer, x)
  local travelled = pointer.x - x
  local direction = travelled > 0 and 1 or -1
  local recent = love.timer.getTime() - pointer.sampleAt < 0.09
  local flick = recent and -pointer.speed * direction or 0
  if flick > 500 or (math.abs(travelled) >= 48 and flick > -500) then
    title.select(view, direction)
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

local function background(cover, portrait)
  return "assets/player/" .. cover .. (portrait and "-portrait.jpg" or "-landscape.jpg")
end

-- Loads at most one missing cover picture and reports whether none is left.
local function preload(covers, portrait)
  for _, cover in ipairs(covers) do
    local art, logo = background(cover, portrait), "assets/player/" .. cover .. "-logo.png"
    if not theme.cached(art) then theme.image(art); return false end
    if not theme.cached(logo) then theme.image(logo); return false end
  end
  return true
end

function title.draw(view)
  local width, height = view.width, view.height
  local portrait = height > width
  if view.pointer and view.pointer.paging then
    view.coverHeld = true
  else
    if view.coverHeld then
      -- Settle from wherever the finger let go, also after a cancelled touch.
      view.coverHeld, view.coverFrom, view.coverAt = nil, view.coverPosition, view.now
    end
    local started = math.min((view.now - view.coverAt) / 0.26, 1)
    view.coverPosition = view.cover + (view.coverFrom - view.cover) * (1 - started) ^ 3
  end
  local covers = coverList(view)
  for index, cover in ipairs(covers) do
    local left = (index - view.coverPosition) * width
    if left > -width and left < width then
      love.graphics.setScissor(math.max(0, left), 0, math.min(left + width, width) - math.max(0, left), height)
      theme.art(background(cover, portrait), left, 0, width, height, true)
      local logo = width < 600 and width * 0.58 or 360
      theme.art("assets/player/" .. cover .. "-logo.png", left + (width - logo) / 2, 120, logo, logo * 0.36)
      love.graphics.setScissor()
    end
  end
  -- Decode the neighbouring covers while the title rests, one picture per
  -- frame, so the first swipe to each of them never stops to load it.
  local loaded = (portrait and "portrait" or "landscape") .. #covers
  if view.coversLoaded ~= loaded and not view.pointer and view.now - view.coverAt > 0.3 and
      preload(covers, portrait) then
    view.coversLoaded = loaded
  end

  local y = math.max(height / 2, height - 196)
  local classic = view.cover == 1
  local island = covers[view.cover] == "shovey-island" and view.islandApp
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
  if view.cover < #covers then
    arrow(view, width - 60, height / 2 - 24, true)
  end
  local dotsWidth = (#covers - 1) * 16 + 22
  local dotsX = (width - dotsWidth) / 2
  theme.box(dotsX - 10, y + 78, dotsWidth + 20, 24, 0x18311c, nil, 12, 0.71)
  for index = 1, #covers do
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
