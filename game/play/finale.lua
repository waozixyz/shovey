local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local board = require("../play/shovey_board")
local atlas = require("../ui/sprite_atlas")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local finale = {}
local neighbor = rules.ShoveyNeighbor
local sailSeconds, restSeconds, fadeSeconds, rowSeconds = 14, 1.6, 2.5, 2.6

local function water(game, at)
  return at >= 0 and game.tiles[at] == 64 and game.ground[at] == 64 and game.objects[at] == 0
end

local function bridge(game)
  local player = game.player
  return game.tiles[player] ~= 64 and
    ((water(game, neighbor(player, 0)) and water(game, neighbor(player, 2))) or
     (water(game, neighbor(player, 1)) and water(game, neighbor(player, 3))))
end

local function boatWalk(game)
  local queue, first = { game.player }, 1
  local path = { [game.player] = "" }
  while first <= #queue do
    local at = queue[first]
    first = first + 1
    for side = 0, 3 do
      local trial = rules.ShoveyCopy(game)
      trial.player = at
      if rules.ShoveyMove(trial, side) and not trial.lost and not path[trial.player] then
        local route = path[at] .. side
        if trial.won and trial.ground[trial.player] == rules.SHOVEY_BOAT then return route end
        queue[#queue + 1], path[trial.player] = trial.player, route
      end
    end
  end
end

function finale.update(view, act)
  local game = view.game
  if game.level ~= view.campaign.count or view.secretParent then return end
  view.finale = view.finale or {}
  local state = view.finale
  if view.slide or view.edge or game.lost then return end
  if game.won then
    state.wonAt = state.wonAt or view.now
    local elapsed = view.now - state.wonAt
    local aboard = game.ground[game.player] == rules.SHOVEY_BOAT
    local wait = aboard and sailSeconds or restSeconds
    state.sail = aboard and math.min(1, elapsed / wait) or nil
    state.shade = math.max(0, math.min(1, (elapsed - wait + fadeSeconds) / fadeSeconds))
    if elapsed >= wait then state.endAt = state.endAt or view.now end
    return
  end
  if rules.ShoveyRemaining(game) ~= 0 then
    state.beside = nil
    return
  end
  if state.walk then
    if view.now >= state.walkAt then
      local direction = tonumber(string.sub(state.walk, 1, 1))
      state.walk = #state.walk > 1 and string.sub(state.walk, 2) or nil
      state.walkAt = view.now + 0.16
      act(view, direction)
    end
    return
  end
  for side = 0, 3 do
    local at = neighbor(game.player, side)
    if at >= 0 and game.ground[at] == rules.SHOVEY_BOAT then
      state.beside = state.beside or view.now
      if view.now - state.beside >= 0.25 then state.beside = nil; act(view, side) end
      return
    end
  end
  state.beside = nil
  if not bridge(game) then
    state.tried = nil
  elseif state.tried ~= game.player then
    state.tried, state.walkAt = game.player, view.now + 0.16
    state.walk = boatWalk(game)
    if state.walk then view.gesture = nil end
  end
end

local function ease(share)
  local t = math.max(0, math.min(1, share))
  return t * t * (3 - 2 * t)
end

local function preview(view, level, grid)
  local cache = view.finale.previews or {}
  view.finale.previews = cache
  local entry = cache[level]
  if not entry then
    local game = {}
    if not engine.ShoveyLoad(view.campaign, game, level) then return end
    entry = { game = game }
    cache[level] = entry
  end
  local key = grid.landscape and "landscape" or "portrait"
  entry[key] = entry[key] or board.layers(entry.game, 0, grid.landscape)
  board.draw(view.sheet, entry.game, grid, entry[key], 0, true)
end

local function ocean(view, grid, focusX, focusY, zoom)
  local cell = grid.cell
  local left = grid.x + math.floor((focusX - view.width / zoom / 2 - grid.x) / cell) * cell
  local top = grid.y + math.floor((focusY - view.height / zoom / 2 - grid.y) / cell) * cell
  local width, height = math.ceil(view.width / zoom / cell) + 1, math.ceil(view.height / zoom / cell) + 1
  local sprite = board.KindSprite(view.game, 64, -1, view.now, grid.landscape)
  love.graphics.setColor(1, 1, 1, 1)
  for row = 0, height - 1 do
    for column = 0, width - 1 do
      atlas.draw(view.sheet, sprite, grid.landscape, left + column * cell, top + row * cell, cell, cell)
    end
  end
end

local areas = { { 0, 1 }, { 0, -1 }, { 1, 0 }, { 1, 1 }, { 1, -1 }, { 2, 0 }, { 2, 1 }, { 2, -1 } }

local function scene(view, grid)
  local state = view.finale
  local midX, midY = view.width / 2, view.height / 2
  local focusX, focusY, zoom = midX, midY, 1
  if state.sail then
    local x, y = board.cellPosition(grid, view.game.player)
    local follow = ease(state.sail / 0.35)
    focusX = midX + (x + (1.5 + board.sailTravel(state.sail)) * grid.cell - midX) * follow
    focusY = midY + (y - 0.5 * grid.cell - midY) * follow
    zoom = 1 - 0.3 * ease((state.sail - 0.08) / 0.45)
  end
  love.graphics.push()
  love.graphics.translate(midX - focusX * zoom, midY - focusY * zoom)
  love.graphics.scale(zoom, zoom)
  ocean(view, grid, focusX, focusY, zoom)
  for index, area in ipairs(areas) do
    local level = index == 1 and levels.SHOVEY_SECRET_UP or (index == 2 and levels.SHOVEY_SECRET_DOWN or view.game.level - index + 2)
    if level >= 1 and view.campaign.boards[level] then
      local dx, dy = area[2], -area[1]
      if grid.landscape then dx, dy = -area[1], -area[2] end
      preview(view, level, { x = grid.x + dx * grid.columns * grid.cell, y = grid.y + dy * grid.rows * grid.cell,
        cell = grid.cell, landscape = grid.landscape, columns = grid.columns, rows = grid.rows })
    end
  end
  board.draw(view.sheet, view.game, grid, board.layers(view.game, view.now, grid.landscape), view.skin or 0, true,
    view.now, state.sail)
  love.graphics.pop()
end

local function credits(view, state, landscape)
  local elapsed = view.now - state.endAt
  local columns, gap = landscape and 4 or 3, 12
  local width = (view.width - gap * (columns + 1)) / columns
  local height = width * (landscape and 3 / 5 or 5 / 3)
  local stride = height + gap
  local count = view.campaign.count
  local rows = math.ceil(count / columns)
  local rolled = elapsed / rowSeconds * stride
  local first = math.floor(rolled / stride)
  for row = first, first + math.floor(view.height / stride) + 1 do
    local y = gap + row * stride - rolled
    for column = 0, columns - 1 do
      local level = row % rows * columns + column + 1
      if level <= count then
        preview(view, level, board.layout(gap + column * (width + gap), y, width, height, landscape, false))
      end
    end
  end
  theme.box(0, 0, view.width, view.height, theme.background, nil, nil, 1 - math.min(1, elapsed / fadeSeconds) / 3)
  local middle = view.height * 0.42
  theme.text(text("shovey_the_end"), 16, middle - 44, view.width - 32, 72, 52)
  theme.text(text("shovey_finale"), 24, middle + 36, view.width - 48, 64, 18)
  theme.hit(view, 0, 0, view.width, view.height, function() view:leaveFinale() end, false, "leave-finale")
end

function finale.draw(view, grid)
  local state = view.finale
  if not state or not (state.walk or state.wonAt) then return false end
  if state.endAt then
    credits(view, state, grid.landscape)
    return true
  end
  scene(view, grid)
  if state.shade and state.shade > 0 then
    theme.box(0, 0, view.width, view.height, theme.background, nil, nil, state.shade)
  end
  return true
end

return finale
