local json = require("../puzzle/json")
local theme = require("../ui/shovey_theme")
local route = require("./world_map_progression")
local layout = require("./world_map_layout")
local camera = require("./world_map_camera")
local text = require("../i18n/locales").text
local map = {}
local art = "assets/shovey/world-map/"
local HEADER, PANEL = 56, 112
local scenes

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
  local x, y = layout.position(level, view.landscape, scale)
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
  camera.move(cursor, view.mapLevel, view.campaign.count, view.landscape, scale, vertical * 90, side)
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
  for level = 1, math.min(view.campaign.count, 175) do
    local x, y = layout.position(level, view.landscape, scale)
    x, y = x - view.mapX, y - view.mapY
    if x + 31 >= 0 and x - 31 < view.width and y + 31 >= 0 and y - 31 < height then
      local available = route.available(view.progress, level, view.campaign.count)
      local complete = view.progress.completed[level]
      round("fill", x, y, 26, 0x304c2e)
      round("fill", x, y, 23.5, complete and 0xf7df81 or (available and 0x75deaf or 0x4f5b67))
      if not available then
        theme.box(x - 5, y - 1, 10, 9, 0xc8d0a2, nil, 1)
        round("line", x, y - 2, 3, 0xc8d0a2)
      elseif view.mapLevel == level then
        centerX, centerY = x, y
      end
      if complete then
        theme.box(x - 14, y + 24, 28, 24, 0x183b28, nil, 10, 0.92)
        theme.text("★", x - 14, y + 24, 28, 24, 16, "center", 0xffe048)
      end
      if available then
        theme.hit(view, x - 28, y - 28, 56, 56, function()
          if view.mapLevel == level and view.mapClickLevel == level and view.now - view.mapClickAt < 0.42 then
            view:play(level, true)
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
    view:play(view.mapLevel, true)
  elseif key == "left" or key == "up" or key == "a" or key == "w" or key == "right" or key == "down" or key == "d" or key == "s" then
    local backward = key == "left" or key == "up" or key == "a" or key == "w"
    local direction = backward and -1 or 1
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
  theme.text(text("shovey_level") .. " " .. route.label(view.mapLevel), 16, panelTop + 4, width - 32, 32, 20)
  local button = math.min(280, width - 48)
  theme.action(view, (width - button) / 2, panelTop + 43, button, 50, text("shovey_play"), function()
    view:play(view.mapLevel, true)
  end, true)
end

return map
