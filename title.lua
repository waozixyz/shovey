local theme = require("./shovey_theme")
local text = require("./locales").text
local title = {}
local covers = { "shovey", "shovey-island", "shovey-editor" }
local shopArt = "assets/shovey/shop/"

function title.select(view, delta)
  local nextCover = math.max(1, math.min(#covers, view.cover + delta))
  if nextCover ~= view.cover then
    view.cover = nextCover
    view.coverFrom = view.coverPosition
    view.coverAt = view.now
  end
end

function title.activate(view)
  if view.cover == 1 then
    view:open("play")
  elseif view.cover == 2 then
    view:open("island")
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
  theme.hit(view, x, y, 48, 48, function() title.select(view, right and 1 or -1) end)
end

function title.draw(view)
  local width, height = view.width, view.height
  local portrait = height > width
  local started = math.min((view.now - view.coverAt) / 0.26, 1)
  view.coverPosition = view.cover + (view.coverFrom - view.cover) * (1 - started) ^ 3
  for index, cover in ipairs(covers) do
    local left = (index - view.coverPosition) * width
    if left > -width and left < width then
      love.graphics.setScissor(math.max(0, left), 0, math.min(left + width, width) - math.max(0, left), height)
      theme.art("assets/player/" .. cover .. (portrait and "-portrait.jpg" or "-landscape.jpg"), left, 0, width, height, true)
      local logo = width < 600 and width * 0.58 or 360
      theme.art("assets/player/" .. cover .. "-logo.png", left + (width - logo) / 2, 120, logo, logo, false)
      love.graphics.setScissor()
    end
  end

  local y = math.max(height / 2, height - 196)
  local classic = view.cover == 1
  local rowWidth = math.min(width - 48, 348)
  local actionWidth = classic and rowWidth - 72 or math.min(width - 64, 280)
  local x = classic and (width - rowWidth) / 2 + 72 or (width - actionWidth) / 2
  local action = classic and text("shovey_level") .. " " .. view.game.level or
    text(view.cover == 2 and "shovey_play" or "shovey_open")
  theme.action(view, x, y, actionWidth, 64, action, function() title.activate(view) end, true)
  if classic then
    theme.icon(view, x - 72, y, 64, "assets/shovey/controls/levels.png", function() view:open("map") end, true)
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
  theme.icon(view, 12, 72, 44, shopArt .. "chest-closed.png", function() view:open("rewards") end)
  theme.icon(view, width - 104, 12, 44, shopArt .. "book.png", function() view:open("collectibles") end)
  theme.art(shopArt .. "coins.png", 60, 14, 24, 24)
  theme.text(tostring(view.coins or 0), 88, 16, 64, 24, 15, "left")
end

return title
