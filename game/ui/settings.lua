local theme = require("./shovey_theme")
local text = require("../i18n/locales").text
local pip = require("../guide/guide_view")
local guide = require("../guide/guide")
local rules = require("../puzzle/rules")
local board = require("../play/shovey_board")
local atlas = require("./sprite_atlas")
local campaignUpdates = require("../profile/campaign_updates")
local settings = {}
local art = "assets/shovey/controls/"

function settings.load(view)
  view.muted = love.filesystem.read("sound") == "muted"
  local choice = love.filesystem.read("controls")
  view.pad = choice == "on"
  view.controlsChosen = view.pad or choice == "off"
end

function settings.setMuted(view, muted)
  if not love.filesystem.write("sound", muted and "muted" or "on") or not love.filesystem.flush() then return false end
  view.muted = muted
  if muted and view.sound then view.sound:stop() end
  return true
end

function settings.setPad(view, enabled)
  if not love.filesystem.write("controls", enabled and "on" or "off") or not love.filesystem.flush() then return false end
  view.pad, view.controlsChosen = enabled, true
  return true
end

function settings.dismiss(view)
  if view.page == "guide" then view:back() end
  view:back()
end

local function option(view, x, y, width, caption, selected, action)
  theme.choice(view, x, y, width, 44, caption, action, selected, true)
end

function settings.choose(view)
  view.targets = {}
  local width, height = math.min(view.width - 24, 500), 212
  local x, y = (view.width - width) / 2, (view.height - height) / 2
  theme.box(0, 0, view.width, view.height, 0x000000, nil, nil, 0.62)
  theme.box(x, y, width, height, theme.base, theme.border, 18)
  theme.text(text("shovey_controls_choose"), x + 12, y + 8, width - 24, 46, 22)
  local half = (width - 44) / 2
  for index, mode in ipairs({ "swipe", "pad" }) do
    local left = x + 16 + (index - 1) * (half + 12)
    theme.action(view, left, y + 66, half, 56, text("shovey_controls_" .. mode), function()
      if settings.setPad(view, index == 2) then view:invalidateControls() else view.saveFailed = true end
    end, index == 1)
    theme.text(text("shovey_controls_" .. mode .. "_hint"), left + 2, y + 126, half - 4, 64, 14, "center")
  end
end

local function panel(view, label)
  view.targets = {}
  theme.box(0, 0, view.width, view.height, 0x000000, nil, nil, 128 / 255)
  local width, height = math.min(view.width - 24, 440), math.min(view.height - 24, 490)
  local x, y = (view.width - width) / 2, (view.height - height) / 2
  theme.hit(view, 0, 0, view.width, view.height, function() settings.dismiss(view) end,
    false, "outside-settings")
  theme.box(x, y, width, height, theme.base, nil, 14)
  theme.hit(view, x, y, width, height, function() end, false, "settings-panel")
  theme.text(label, x + 48, y + 5, width - 96, 40, 22, "center", nil, true)
  local closeX, closeY = x + width - 42, y + 6
  theme.box(closeX, closeY, 36, 36, 0xd6d5bf, nil, 18)
  theme.color(theme.textColor)
  love.graphics.setLineWidth(1.5)
  love.graphics.line(closeX + 13, closeY + 13, closeX + 23, closeY + 23)
  love.graphics.line(closeX + 23, closeY + 13, closeX + 13, closeY + 23)
  love.graphics.setLineWidth(1)
  theme.hit(view, closeX, closeY, 36, 36, function() settings.dismiss(view) end, 18, "close-settings")
  return x + 18, y + 58, width - 36, y + height - 16
end

local function endScroll(view, left, top, width, height, content)
  theme.unclip(view)
  view.scrollMax = math.max(0, content - height)
  if view.scrollMax > 0 then
    local thumb = math.min(height, math.max(56, height * height / content))
    local y = top + math.min(view.scroll, view.scrollMax) / view.scrollMax * (height - thumb)
    theme.box(left + width - 8, y, 6, thumb, 0xb3b3a2, nil, 3)
  end
end

function settings.draw(view)
  local left, top, areaWidth, bottom = panel(view, text("shovey_settings"))
  local width = areaWidth - 16
  local height = math.max(0, bottom - top - 66)
  local friend = view.game.level >= 1 and view.game.level < view.campaign.count
  local body = 220 + (friend and 52 or 0) + (view.campaignUpdates and 90 or 0)
  view.scroll = math.min(view.scroll, math.max(0, body - height))
  local y = top - view.scroll
  local half = (width - 8) / 2
  theme.scrollClip(view, left, top, width, height)
  theme.text(text("shovey_sound"), left, y, width / 2, 44, 18, "left")
  theme.icon(view, left + width - 48, y, 44, art .. (view.muted and "sound-off.png" or "sound-on.png"), function()
    if not settings.setMuted(view, not view.muted) then view.saveFailed = true end
  end, true)
  y = y + 60
  theme.text(text("shovey_controls_setting"), left, y, width, 28, 16, "left")
  option(view, left, y + 34, half, text("shovey_controls_swipe"), not view.pad, function()
    if not settings.setPad(view, false) then view.saveFailed = true end
  end)
  option(view, left + half + 8, y + 34, half, text("shovey_controls_pad"), view.pad, function()
    if not settings.setPad(view, true) then view.saveFailed = true end
  end)
  y = y + 90
  if view.campaignUpdates then
    local updates = view.campaignUpdates
    theme.text(text("shovey_updates_setting"), left, y, width, 28, 16, "left")
    option(view, left, y + 34, half, text("shovey_updates_no"), not updates.enabled, function()
      if not campaignUpdates.set(updates, false) then view.saveFailed = true end
    end)
    option(view, left + half + 8, y + 34, half, text("shovey_updates_yes"), updates.enabled, function()
      if not campaignUpdates.set(updates, true) then view.saveFailed = true end
    end)
    y = y + 90
  end
  if friend then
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
  endScroll(view, left, top, areaWidth, height, body)
  theme.action(view, left, bottom - 52, areaWidth, 48, text("shovey_continue"), function() view:back() end, true)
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
  local left, top, areaWidth, bottom = panel(view, text("shovey_guide"))
  local width = areaWidth - 16
  local half = (width - 8) / 2
  local y = top - view.scroll
  local available = math.max(0, bottom - top - 66)
  theme.scrollClip(view, left, top, width, available)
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
        theme.text(copy, left + 12, y + 54, width - 24, font:getHeight(), 14, "left")
      end
      y = y + height + 10
    end
  end
  endScroll(view, left, top, areaWidth, available, y + view.scroll - top)
  theme.action(view, left, bottom - 52, areaWidth, 48, text("shovey_settings"), function() view:back() end)
end

return settings
