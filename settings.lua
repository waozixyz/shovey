local theme = require("./shovey_theme")
local locales = require("./locales")
local text = locales.text
local pip = require("./guide_view")
local guide = require("./guide")
local rules = require("./rules")
local board = require("./shovey_board")
local atlas = require("./sprite_atlas")
local settings = {}
local art = "assets/shovey/controls/"

function settings.load(view)
  view.muted = love.filesystem.read("sound") == "muted"
  view.pad = love.filesystem.read("controls") == "on"
end

function settings.dismiss(view)
  if view.page == "guide" then view:back() end
  view:back()
end

local function option(view, x, y, width, caption, selected, action)
  theme.box(x, y, width, 44, selected and theme.selected or 0xffedc5, nil, 12)
  theme.text(caption, x + 8, y, width - 16, 44, 16, "center", selected and theme.selectedText or nil, true)
  theme.hit(view, x, y, width, 44, action)
end

local function panel(view, label)
  view.targets = {}
  theme.box(0, 0, view.width, view.height, 0x0c1819, nil, nil, 0.52)
  local width, height = math.min(view.width - 24, 440), math.min(view.height - 24, 490)
  local x, y = (view.width - width) / 2, (view.height - height) / 2
  theme.hit(view, 0, 0, view.width, view.height, function(px, py)
    if px < x or px >= x + width or py < y or py >= y + height then settings.dismiss(view) end
  end)
  theme.box(x, y, width, height, theme.background, theme.border, 18)
  theme.text(label, x + 16, y + 4, width - 110, 48, 24, "left")
  option(view, x + width - 86, y + 6, 74, text("shovey_close"), false, function() settings.dismiss(view) end)
  return x + 16, y + 56, width - 32, y + height - 64
end

function settings.draw(view)
  local left, top, width, foot = panel(view, text("shovey_settings"))
  local height = math.max(0, foot - top - 8)
  local y = top - view.scroll
  local half = (width - 8) / 2
  theme.clip(view, left, top, width, height)
  theme.text(text("shovey_sound"), left, y, width / 2, 44, 18, "left")
  theme.icon(view, left + width - 48, y, 44, art .. (view.muted and "sound-off.png" or "sound-on.png"), function()
    local muted = not view.muted
    if love.filesystem.write("sound", muted and "muted" or "on") then
      view.muted = muted
      if muted and view.sound then view.sound:stop() end
    end
  end, true)
  y = y + 60
  theme.text(text("shovey_controls_setting"), left, y, width, 28, 16, "left")
  option(view, left, y + 34, half, text("shovey_controls_swipe"), not view.pad, function()
    if love.filesystem.write("controls", "off") then view.pad = false end
  end)
  option(view, left + half + 8, y + 34, half, text("shovey_controls_pad"), view.pad, function()
    if love.filesystem.write("controls", "on") then view.pad = true end
  end)
  y = y + 90
  if view.game.level >= 1 and view.game.level < view.campaign.count then
    theme.action(view, left, y, width, 44, text("shovey_friend_replay"), function()
      pip.replay(view)
      view:back()
    end)
    y = y + 52
  end
  theme.action(view, left, y, width, 44, text("shovey_guide"), function()
    view.guideAll = false
    view:open("guide")
  end)
  local names, current = locales.languages()
  y = y + 56
  for index, language in ipairs(names) do
    option(view, left + (index - 1) % 2 * (half + 8), y + math.floor((index - 1) / 2) * 52,
      half, language[2], index == current, function() locales.select(index) end)
  end
  theme.unclip(view)
  view.scrollMax = math.max(0, y + view.scroll - top + math.ceil(#names / 2) * 52 - height)
  theme.action(view, left, foot + 4, width, 48, text("shovey_continue"), function() view:back() end, true)
end

local function tile(view, kind, x, y)
  local floor = rules.ShoveyPitColor(kind) > 0 or rules.ShoveyBallColor(kind) > 0 or rules.ShoveyCrate(kind) or
    rules.ShoveyPaintColor(kind) > 0 or kind == 19 or kind == 21 or kind == 56 or
    (kind >= 25 and kind <= 29) or kind == 32 or (kind >= 33 and kind <= 38) or
    (kind >= 53 and kind <= 55) or kind == 40 or kind == 72 or rules.ShoveyMirror(kind) or
    kind == rules.SHOVEY_BEES or kind == rules.SHOVEY_HIVE
  love.graphics.setColor(1, 1, 1, 1)
  if floor then
    atlas.draw(view.sheet, (kind == 29 or kind == 32) and "tile-31" or "tile-0", view.landscape, x, y, 40, 40)
  end
  local sprite = kind == 10 and board.PlayerSprite(view.game, view.landscape, view.skin) or
    board.KindSprite(view.game, kind, -1, view.now, view.landscape)
  atlas.draw(view.sheet, sprite, view.landscape, x, y, 40, 40)
end

function settings.guide(view)
  local left, top, width, foot = panel(view, text("shovey_guide"))
  width = width - 16
  local half = (width - 8) / 2
  local y = top - view.scroll
  local available = math.max(0, foot - top - 8)
  theme.clip(view, left, top, width, available)
  option(view, left, y, half, text("shovey_guide_level"), not view.guideAll, function()
    view.guideAll, view.scroll = false, 0
  end)
  option(view, left + half + 8, y, half, text("shovey_guide_all"), view.guideAll, function()
    view.guideAll, view.scroll = true, 0
  end)
  local topics = guide.topics(view.game)
  y = y + 60
  for topic = 0, #guide.keys do
    if view.guideAll or topics[topic] then
      local copy = text(guide.keys[topic])
      local font = theme.font(14)
      local _, lines = font:getWrap(copy, width - 24)
      local height = #lines * font:getHeight() + 70
      if y < top + available and y + height > top then
        theme.box(left, y, width, height, 0xfffae7, 0xcfc7a4, 12)
        local first, second = guide.pictures(topic)
        tile(view, first, left + 12, y + 8)
        theme.text("→", left + 56, y + 10, 28, 36, 20)
        tile(view, second, left + 88, y + 8)
        theme.text(copy, left + 12, y + 57, width - 24, font:getHeight(), 14, "left")
      end
      y = y + height + 10
    end
  end
  theme.unclip(view)
  view.scrollMax = math.max(0, y + view.scroll - top - available)
  theme.action(view, left, foot + 4, width + 16, 48, text("shovey_settings"), function() view:back() end)
end

return settings
