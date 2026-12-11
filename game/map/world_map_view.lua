local json = require("../puzzle/json")
local theme = require("../ui/shovey_theme")
local route = require("./world_map_progression")
local layout = require("./world_map_layout")
local camera = require("./world_map_camera")
local levels = require("../puzzle/levels")
local secret = require("./secret_travel")
local account = require("../profile/account")
local results = require("../profile/level_results")
local text = require("../i18n/locales").text
local map = {}
local art = "assets/shovey/world-map/"
local HEADER, PANEL = 56, 112
local scenes
local rooms = { levels.CHEST_LEVEL, levels.SHOVEY_SECRET_UP, levels.SHOVEY_SECRET_DOWN }
local roomLabels = { [levels.CHEST_LEVEL] = "21-S", [levels.SHOVEY_SECRET_UP] = "159-S1", [levels.SHOVEY_SECRET_DOWN] = "159-S2" }

local function roomAnchor(level)
  return level == levels.CHEST_LEVEL and secret.CHEST_PARENT_LEVEL or 175
end

local function position(level, wide, scale)
  if roomLabels[level] then return layout.secretPosition(level, roomAnchor(level), wide, scale) end
  return layout.position(level, wide, scale)
end

local function activate(view, level)
  if roomLabels[level] then
    if view.pendingCompletionCoin then return end
    local parent = view.game
    local room = secret.select(view.campaign, parent, level, love.filesystem.read)
    if not room then return end
    view.secretParent, view.game = parent, room
    view.layers, view.slide, view.effects, view.edge = nil, nil, nil, nil
    view.secretWonAt, view.enteredAt, view.tickAt = nil, view.now, view.now + 1
    view:open("play")
    return
  end
  view:play(level, true)
end

local function metrics(view)
  local width, height = view.width, view.height
  local landscape = view.landscape
  local _, _, artWidth, artHeight = layout.worldBounds(landscape, 1)
  local scale = landscape and height / artHeight or math.max(0.41, width / artWidth)
  local cameraHeight = height > 168 and height - PANEL or height
  return scale, cameraHeight
end

local function clampCamera(view, scale, cameraHeight)
  local wide = view.landscape
  local _, _, width, height = layout.worldBounds(wide, scale)
  view.mapX = math.max(0, math.min(math.max(0, width - view.width), view.mapX))
  view.mapY = math.max(0, math.min(math.max(0, height - cameraHeight), view.mapY))
end

local function focus(view, level)
  view.mapLevel = level
  view.mapRail = nil
  local scale, cameraHeight = metrics(view)
  local x, y = position(level, view.landscape, scale)
  view.mapX, view.mapY = x - view.width / 2, y - cameraHeight / 2
  clampCamera(view, scale, cameraHeight)
end

local function initialLevel(view)
  local level = view.game.level
  if not view.progress.completed[level] and route.available(view.progress, level, view.campaign.count) then
    return level
  end
  local visited = {}
  while level and not visited[level] do
    visited[level] = true
    if not view.progress.completed[level] then
      return level
    end
    level = route.next(view.progress, level, view.campaign.count)
  end
  for candidate = view.campaign.count, 1, -1 do
    if route.available(view.progress, candidate, view.campaign.count) then
      return candidate
    end
  end
  return 1
end

function map.open(view)
  view.mapLevel = initialLevel(view)
  view.mapWidth = nil
  view.mapClickLevel = nil
  view.mapRooms = {}
  for _, room in ipairs(rooms) do
    if view.campaign.boards and secret.discovered(view.campaign, room, love.filesystem.read) then
      view.mapRooms[#view.mapRooms + 1] = room
    end
  end
end

function map.pan(view, dx, dy)
  if not view.mapX then
    return
  end
  view.mapRail, view.mapClickLevel = nil, nil
  view.mapX, view.mapY = view.mapX - dx, view.mapY - dy
  clampCamera(view, metrics(view))
end

function map.wheel(view, horizontal, vertical, pointer)
  if not view.mapX then return end
  if vertical == 0 then map.pan(view, horizontal * 90, 0); return end
  local scale, cameraHeight = metrics(view)
  local cursor = view.mapRail or { branches = {}, past = 0 }
  view.mapRail = cursor
  local side = not pointer and 0 or (pointer < view.width / 2 and -1 or 1)
  local level = view.mapLevel
  camera.move(cursor, roomLabels[level] and roomAnchor(level) or level, view.campaign.count, view.landscape, scale, vertical * 90, side)
  view.mapClickLevel = nil
  if not cursor.edge then return end
  local x, y = camera.point(cursor, view.landscape, scale)
  view.mapX, view.mapY = x - view.width / 2, y - cameraHeight / 2
  clampCamera(view, scale, cameraHeight)
  local startX, startY = view.mapX, view.mapY
  if view.landscape then view.mapX = view.mapX + cursor.past else view.mapY = view.mapY - cursor.past end
  clampCamera(view, scale, cameraHeight)
  cursor.past = view.landscape and view.mapX - startX or startY - view.mapY
end

local function round(mode, x, y, radius, color, alpha)
  theme.color(color, alpha)
  love.graphics.circle(mode, x, y, radius)
end

local function nodes(view, scale, height)
  local centerX, centerY
  local count = math.min(view.campaign.count, 175)
  local owner = account.owner()
  for index = 1, count + #view.mapRooms do
    local level = index <= count and index or view.mapRooms[index - count]
    local isRoom = roomLabels[level] ~= nil
    local x, y = position(level, view.landscape, scale)
    x, y = x - view.mapX, y - view.mapY
    if x + 31 >= 0 and x - 31 < view.width and y + 31 >= 0 and y - 31 < height then
      local available = isRoom or route.available(view.progress, level, view.campaign.count)
      local complete = not isRoom and view.progress.completed[level]
      round("fill", x, y, 26, 0x304c2e)
      round("fill", x, y, 23.5, complete and 0xf7df81 or (available and 0x75deaf or 0x4f5b67))
      if isRoom and view.mapLevel ~= level then
        theme.text("?", x - 16, y - 16, 32, 32, 22, "center")
      elseif not available then
        theme.box(x - 5, y - 1, 10, 9, 0xc8d0a2, nil, 1)
        round("line", x, y - 2, 3, 0xc8d0a2)
      elseif view.mapLevel == level then
        centerX, centerY = x, y
      end
      if complete then
        local rating = view.levelResultsHost and results.classicBest(view, owner, level).stars or 0
        local stars = rating > 0 and 3 or 1
        local width = stars == 1 and 28 or 56
        theme.box(x - width / 2, y + 24, width, 24, 0x183b28, nil, 10, 0.92)
        for star = 1, stars do
          theme.text("★", x + (star - (stars + 1) / 2) * 17 - 8.5, y + 24, 17, 24, 16, "center",
            (stars == 1 or star <= rating) and 0xffe048 or 0x404836)
        end
      end
      if available then
        theme.hit(view, x - 28, y - 28, 56, 56, function()
          if view.mapLevel == level and view.mapClickLevel == level and view.now - view.mapClickAt < 0.42 then
            activate(view, level)
          else
            view.mapLevel = level
            view.mapRail = nil
            view.mapClickLevel, view.mapClickAt = level, view.now
          end
        end, 28, "map-level-" .. level)
      end
    end
  end
  if centerX then
    love.graphics.setLineWidth(2.5)
    round("line", centerX, centerY, 29.75, 0xffde6e, 0.28)
    love.graphics.setLineWidth(3)
    round("line", centerX, centerY, 27, 0xf4c43a)
    love.graphics.setLineWidth(1)
    round("fill", centerX, centerY + 4.5, 19.5, 0x283c1e, 0.24)
    round("fill", centerX, centerY + 4.5, 17, 0x283c1e, 0.33)
    theme.art(art .. "shovey-avatar.png", centerX - 25, centerY - 27, 50, 50)
  end
end

function map.key(view, key)
  if key == "return" or key == "space" then
    activate(view, view.mapLevel)
  elseif key == "left" or key == "up" or key == "a" or key == "w" or key == "right" or key == "down" or key == "d" or key == "s" then
    local backward = key == "left" or key == "up" or key == "a" or key == "w"
    local direction = backward and -1 or 1
    if roomLabels[view.mapLevel] then focus(view, roomAnchor(view.mapLevel)); return end
    for level = view.mapLevel + direction, backward and 1 or view.campaign.count, direction do
      if route.available(view.progress, level, view.campaign.count) then focus(view, level); return end
    end
  end
end

function map.draw(view)
  if not scenes then
    scenes = json.decode(assert(love.filesystem.read(art .. "scenes.json"))).scenes
  end
  local width, height = view.width, view.height
  local scale, cameraHeight = metrics(view)
  if view.mapWidth ~= width or view.mapHeight ~= height then
    focus(view, view.mapLevel)
    view.mapWidth, view.mapHeight = width, height
  end
  local panelTop = cameraHeight
  theme.box(0, 0, width, height, 0x619d41)
  theme.clip(view, 0, 0, width, height)
  local orientation = view.landscape and "landscape" or "portrait"
  for _, scene in ipairs(scenes) do
    local entry = scene[orientation]
    local bounds = entry.world_bounds_before_zoom
    local x, y = bounds[1] * scale - view.mapX, bounds[2] * scale - view.mapY
    local artWidth, artHeight = bounds[3] * scale, bounds[4] * scale
    if x + artWidth >= 0 and x < width and y + artHeight >= 0 and y < height then
      theme.art(entry.path, x, y, artWidth, artHeight)
    end
  end
  nodes(view, scale, panelTop)
  theme.unclip(view)
  theme.header(view, HEADER, text("shovey_levels"), function() view:back() end)
  theme.icon(view, width - 52, 4, 44, "assets/shovey/controls/levels.png", function() view:open("levels") end, true)
  theme.box(0, panelTop, width, height - panelTop, theme.base, theme.border)
  theme.text(text("shovey_level") .. " " .. (roomLabels[view.mapLevel] or route.label(view.mapLevel)), 16, panelTop + 4, width - 32, 32, 20)
  local button = math.min(280, width - 48)
  theme.action(view, (width - button) / 2, panelTop + 43, button, 50, text("shovey_play"), function()
    activate(view, view.mapLevel)
  end, true)
end

return map
