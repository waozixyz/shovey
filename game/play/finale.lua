local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local board = require("../play/shovey_board")
local atlas = require("../ui/sprite_atlas")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local finale = {}
local neighbor = rules.ShoveyNeighbor
local sailSeconds, restSeconds, openSeconds, fadeSeconds, rowSeconds = 14, 1.6, 0.5, 2.5, 0.9

local function water(game, at)
  return at >= 0 and game.tiles[at] == 64 and game.ground[at] == 64 and game.objects[at] == 0
end

local function bridge(game)
  local player = game.player
  return game.tiles[player] ~= 64 and
    ((water(game, neighbor(player, 0)) and water(game, neighbor(player, 2))) or
     (water(game, neighbor(player, 1)) and water(game, neighbor(player, 3))))
end

-- The way to the boat. A copy of the board tries each step onto a free cell that
-- no route reached yet. Answers the route once found, or false when there is none.
local function boatWalk(game, search)
  local trial = search.trial
  if not trial then search.trial = rules.ShoveyCopy(game); return end
  local queue, path = search.queue, search.path
  local start = love.timer.getTime()
  while search.first <= #queue do
    local at, side = queue[search.first], search.side
    if side == 3 then search.first, search.side = search.first + 1, 0 else search.side = side + 1 end
    local next = neighbor(at, side)
    if next >= 0 and not path[next] and game.objects[next] == 0 and not water(game, next) then
      trial.player = at
      local moved = rules.ShoveyMove(trial, side)
      if moved and not trial.lost and not path[trial.player] then
        local route = path[at] .. side
        if trial.won and trial.ground[trial.player] == rules.SHOVEY_BOAT then return route end
        queue[#queue + 1], path[trial.player] = trial.player, route
      end
      -- A step that changed the board or ended the game needs a fresh copy.
      if trial.won or trial.lost or trial.ground[at] ~= game.ground[at] or trial.ground[next] ~= game.ground[next] or
        trial.tiles[at] ~= game.tiles[at] or trial.tiles[next] ~= game.tiles[next] then
        search.trial = nil
        return
      end
      if love.timer.getTime() - start >= 0.002 then return end
    end
  end
  return false
end

function finale.update(view, act)
  local game = view.game
  if game.level ~= view.campaign.count or view.secretParent then return end
  view.finale = view.finale or {}
  local state = view.finale
  if view.slide or view.edge or game.lost then return end
  -- The voyage starts from a plain page once its pictures are ready. Nothing
  -- moves on that page, so painting may take longer than a frame.
  local ready = finale.prepare(view, game.won and not state.wonAt and 0.03 or 0.002)
  if game.won then
    if not ready then return end
    state.wonAt = state.wonAt or view.now
    local elapsed = math.max(0, view.now - state.wonAt - openSeconds)
    local aboard = game.ground[game.player] == rules.SHOVEY_BOAT
    local wait = aboard and sailSeconds or restSeconds
    state.sail = aboard and math.min(1, elapsed / wait) or nil
    state.shade = math.max(1 - (view.now - state.wonAt) / openSeconds, math.min(1, (elapsed - wait + fadeSeconds) / fadeSeconds))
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
    state.tried, state.search = nil, nil
  elseif state.tried ~= game.player then
    state.tried = game.player
    state.search = { queue = { game.player }, path = { [game.player] = "" }, first = 1, side = 0 }
  elseif state.search then
    local route = boatWalk(game, state.search)
    if route == nil then return end
    state.search = nil
    if route then state.walk, state.walkAt, view.gesture = route, view.now + 0.16, nil end
  end
end

local function ease(share)
  local t = math.max(0, math.min(1, share))
  return t * t * (3 - 2 * t)
end

-- The camera moves out this far while the boat sails.
local FAR = 0.7
local areas = { { 0, 1 }, { 0, -1 }, { 1, 0 }, { 1, 1 }, { 1, -1 } }

-- The sea continues the pattern of the islands, which repeats every four cells.
local function seaSprite(view, landscape, column, row)
  if landscape then column, row = 3 - row, column end
  return atlas.sprite(view.sheet, board.KindSprite(view.game, 64, row * rules.SHOVEY_WIDTH + column, 0, landscape), landscape)
end

-- Enough sea for the furthest view of the camera and the drift of the light on
-- it. Adds one row per call and answers whether that was the last one.
local function paintSea(view, grid, kept)
  local cell = grid.cell
  local columns, rows = math.ceil(view.width / FAR / cell) + 9, math.ceil(view.height / FAR / cell) + 9
  local row = kept.seaRow or 0
  for column = 0, columns - 1 do
    local sprite = seaSprite(view, grid.landscape, column % 4, row % 4)
    kept.sea = kept.sea or love.graphics.newSpriteBatch(sprite.image, columns * rows)
    kept.sea:add(sprite.quad, column * cell, row * cell, 0, cell / sprite.width, cell / sprite.height)
  end
  kept.seaRow = row + 1
  return kept.seaRow >= rows
end

-- Three sets of small wave crests that swell and fade in turn. Each set repeats
-- like the sea, every eight cells.
local crestCells = 8
local function paintCrests(view, grid, kept)
  local cell = grid.cell
  local width, height = math.ceil(cell * 1.3), math.ceil(cell * 0.35)
  local crest = theme.picture(width, height, function()
    love.graphics.clear(0, 0, 0, 0)
    -- A flat bow, thickest in the middle and thin at both ends.
    for step = 0, 23 do
      local t, after = step / 24, (step + 1) / 24
      local rise = math.sin(math.pi * (t + after) / 2)
      theme.color(0xd9fbff, 0.7 * rise)
      love.graphics.rectangle("fill", width * t, height * (0.8 - 0.5 * rise), width * (after - t), height * 0.2 * rise)
    end
  end)
  crest:setFilter("linear", "linear")
  local columns = math.ceil(view.width / FAR / cell / crestCells) + 2
  local rows = math.ceil(view.height / FAR / cell / crestCells) + 2
  local spots = { { { 1, 2 }, { 5.5, 6.2 }, { 3.1, 4.1 } }, { { 4, 0.7 }, { 0.4, 5 }, { 6.6, 1.9 } }, { { 6.3, 3.4 }, { 2.7, 7.3 }, { 1.7, 3.2 } } }
  kept.crests = {}
  for set, places in ipairs(spots) do
    local batch = love.graphics.newSpriteBatch(crest, columns * rows * #places)
    for row = 0, rows - 1 do
      for column = 0, columns - 1 do
        for _, place in ipairs(places) do
          batch:add((column * crestCells + place[1]) * cell, (row * crestCells + place[2]) * cell)
        end
      end
    end
    kept.crests[set] = batch
  end
end

-- Draws PICTURE, which repeats every SPAN, over the whole view from X, Y.
local function drawRepeated(picture, grid, x, y, span, driftX, driftY)
  love.graphics.draw(picture, grid.x + math.floor((x - grid.x - driftX) / span) * span + driftX,
    grid.y + math.floor((y - grid.y - driftY) / span) * span + driftY)
end

local function drawSea(kept, grid, x, y, now)
  local cell = grid.cell
  love.graphics.setColor(1, 1, 1, 1)
  drawRepeated(kept.sea, grid, x, y, cell * 4, 0, 0)
  -- The same light drifts over the still water and makes it glitter.
  local drift = now * cell * 0.22 % (cell * 4)
  love.graphics.setColor(1, 1, 1, 0.45)
  drawRepeated(kept.sea, grid, x, y, cell * 4, drift, cell * 4 - drift)
  for set, batch in ipairs(kept.crests) do
    local turn = (now / 4.5 + set / 3) % 1
    love.graphics.setColor(1, 1, 1, 0.55 * math.sin(math.pi * turn))
    drawRepeated(batch, grid, x, y, cell * crestCells, turn * cell * 0.6, 0)
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- Paints the sea and the islands around the last one, one part per call and
-- only once. Answers whether all of them are ready.
local function preparePart(view, grid)
  local state = view.finale
  local kept = state.islands
  if not kept or kept.grid ~= grid then
    kept = { grid = grid, next = 1, sprites = board.newKept(),
      place = { x = 0, y = 0, cell = grid.cell, landscape = grid.landscape, columns = grid.columns, rows = grid.rows } }
    state.islands = kept
  end
  local area = areas[kept.next]
  if area then
    local level = kept.next == 1 and levels.SHOVEY_SECRET_UP or
      (kept.next == 2 and levels.SHOVEY_SECRET_DOWN or view.game.level - kept.next + 2)
    if level < 1 or not view.campaign.boards[level] then kept.next = kept.next + 1; return end
    local island = kept.island
    if not island then
      island = { game = {}, part = {}, state = {}, walls = {} }
      kept.island = island
    end
    if not island.loaded then
      island.loaded = rules.ShoveyLoadPart(island.part, island.game, level, levels.ShoveyLevelData(view.campaign, level))
      if island.loaded == false then kept.next, kept.island = kept.next + 1, nil end
      return
    end
    local image = board.still(view.sheet, island.state, island.game, kept.place, island.walls, kept.sprites, true)
    if image then
      local dx, dy = area[2], -area[1]
      if grid.landscape then dx, dy = -area[1], -area[2] end
      kept[#kept + 1] = { image = image, x = grid.x + dx * grid.columns * grid.cell, y = grid.y + dy * grid.rows * grid.cell }
      kept.next, kept.island = kept.next + 1, nil
    end
    return
  end
  if not kept.seaReady then kept.seaReady = paintSea(view, grid, kept); return end
  if not kept.crests then paintCrests(view, grid, kept); return end
  if not view.game.won then return true end
  -- The last island itself, once nothing moves on it any more.
  if not kept.home then
    local layers = view.layers
    if not layers or view.boardLandscape ~= grid.landscape then
      view.walls = view.walls or {}
      layers = board.layers(view.game, view.now, grid.landscape, view.walls)
      view.layers, view.boardLandscape, layers.changes = layers, grid.landscape, 0
    end
    kept.home = { layers = layers, at = rules.SHOVEY_CELLS }
  end
  if not kept.homeImage then
    kept.homeImage = board.still(view.sheet, kept.home, view.game, kept.place, view.walls, kept.sprites)
    return
  end
  return true
end

local function scene(view, grid)
  local state = view.finale
  local kept = state.islands
  local midX, midY = view.width / 2, view.height / 2
  local focusX, focusY, zoom = midX, midY, 1
  if state.sail then
    local x, y = board.boatPosition(grid, view.game.player, state.sail)
    local follow = ease(state.sail / 0.35)
    focusX, focusY = midX + (x - midX) * follow, midY + (y - midY) * follow
    zoom = 1 - (1 - FAR) * ease((state.sail - 0.08) / 0.45)
  end
  love.graphics.push()
  love.graphics.translate(midX - focusX * zoom, midY - focusY * zoom)
  love.graphics.scale(zoom, zoom)
  drawSea(kept, grid, focusX - midX / zoom, focusY - midY / zoom, view.now - state.wonAt)
  love.graphics.setBlendMode("alpha", "premultiplied")
  local width, height = grid.columns * grid.cell, grid.rows * grid.cell
  for _, island in ipairs(kept) do
    -- Only the islands in view cost anything.
    if math.abs(island.x + width / 2 - focusX) < width / 2 + midX / zoom and
      math.abs(island.y + height / 2 - focusY) < height / 2 + midY / zoom then
      love.graphics.draw(island.image, island.x, island.y)
    end
  end
  love.graphics.draw(kept.homeImage, grid.x, grid.y)
  love.graphics.setBlendMode("alpha")
  board.drawSailing(view.sheet, view.game, grid, kept.home.layers, view.skin or 0, view.now, state.sail)
  love.graphics.pop()
end

-- The credits show the same small pictures as the level list.
local function preview(view, level, landscape)
  local cache = view.finale.previews
  if not cache or cache.landscape ~= landscape then
    cache = { landscape = landscape }
    view.finale.previews = cache
  end
  if cache[level] == nil then
    local shipped = view.campaignUpdates and view.campaignUpdates.live.shipped
    if not shipped or shipped.boards[level] == view.campaign.boards[level] then
      local folder = landscape and "levels-landscape" or "levels"
      cache[level] = love.graphics.newImage("assets/shovey/previews/" .. folder .. "/" .. level .. ".png")
    else
      local game = {}
      if not engine.ShoveyLoad(view.campaign, game, level) then cache[level] = false; return end
      local grid = board.layout(0, 0, landscape and 200 or 120, landscape and 120 or 200, landscape, false)
      cache[level] = theme.picture(landscape and 200 or 120, landscape and 120 or 200, function()
        board.draw(view.sheet, game, grid, board.layers(game, 0, landscape), 0, true)
      end)
    end
  end
  return cache[level]
end

-- Loads one picture of the first LAST levels that is still missing.
local function loadPreview(view, last, landscape)
  local cache = view.finale.previews
  for level = 1, math.min(last, view.campaign.count) do
    if not cache or cache.landscape ~= landscape or cache[level] == nil then preview(view, level, landscape); return end
  end
end

local function rollSize(view, landscape)
  local columns, gap = landscape and 4 or 3, 12
  local width = (view.width - gap * (columns + 1)) / columns
  local height = width * (landscape and 3 / 5 or 5 / 3)
  return columns, gap, width, height, math.floor(view.height / (height + gap)) + 2
end

-- Gets the voyage ready ahead of time for SECONDS. Answers whether it can start.
function finale.prepare(view, seconds)
  local grid = view.grid
  if not grid or view.staging then return false end
  view.finale = view.finale or {}
  local start, ready = love.timer.getTime(), nil
  repeat ready = preparePart(view, grid) until ready or love.timer.getTime() - start >= seconds
  if not ready or not view.finale.wonAt then return ready end
  local columns, _, _, _, shown = rollSize(view, grid.landscape)
  loadPreview(view, columns * (shown + 1), grid.landscape)
  return true
end

local function credits(view, state, landscape)
  local elapsed = math.max(0, view.now - state.endAt)
  local columns, gap, width, height, shown = rollSize(view, landscape)
  local stride = height + gap
  local count = view.campaign.count
  local rows = math.ceil(count / columns)
  local rolled = elapsed / rowSeconds * stride
  -- The title follows when the last levels have come into view.
  local leaving = (rolled - (rows * stride + gap - view.height)) / stride * rowSeconds / fadeSeconds
  local first = math.floor(rolled / stride)
  loadPreview(view, (first + shown + 1) * columns, landscape)
  for row = first, first + shown - 1 do
    local y = gap + row * stride - rolled
    for column = 0, columns - 1 do
      local level = row * columns + column + 1
      local image = level <= count and preview(view, level, landscape)
      if image then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(image, gap + column * (width + gap), y, 0, width / image:getWidth(), height / image:getHeight())
      end
    end
  end
  theme.box(0, 0, view.width, view.height, theme.background, nil, nil, 1 - math.min(1, elapsed / fadeSeconds) / 3)
  local middle = view.height * 0.42
  theme.text(text("shovey_the_end"), 16, middle - 44, view.width - 32, 72, 52)
  theme.text(text("shovey_finale"), 24, middle + 36, view.width - 48, 64, 18)
  if leaving > 0 then theme.box(0, 0, view.width, view.height, theme.background, nil, nil, math.min(1, leaving)) end
  if leaving >= 1 then view:leaveFinale(); return end
  theme.hit(view, 0, 0, view.width, view.height, function() view:leaveFinale() end, false, "leave-finale")
end

function finale.draw(view, grid)
  local state = view.finale
  if not state or not view.game.won or not view.finaleDismissed then return false end
  if state.endAt then
    credits(view, state, grid.landscape)
    return true
  end
  if not state.wonAt then
    theme.box(0, 0, view.width, view.height, theme.background)
    return true
  end
  scene(view, grid)
  if state.shade > 0 then theme.box(0, 0, view.width, view.height, theme.background, nil, nil, state.shade) end
  return true
end

return finale
