-- Render identical game states directly and through both production caches.
local board = require("../game/play/shovey_board")
local play = require("../game/play/shovey_view")
local atlas = require("../game/ui/sprite_atlas")
local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local campaign = fixture.campaign()

function love.conf(settings)
  settings.identity = "shovey-board-density-test"
end

-- Compare both islands under the same fractional translation and scissor.
-- The direct reference draws all columns, even those outside the viewport.
local function crossing(sheet, grid, target, width, height, scale)
  local a, b = {}, {}
  assert(engine.ShoveyLoad(campaign, a, 29))
  assert(engine.ShoveyLoad(campaign, b, require("../game/puzzle/levels").CHEST_LEVEL))
  local first, second = board.layers(a, 0, grid.landscape), board.layers(b, 0, grid.landscape)
  grid.width, grid.height, grid.crossing = width, height, true
  local draw, calls = atlas.draw, 0
  atlas.draw = function(...) calls = calls + 1; draw(...) end
  local function picture(distance, clipped, direction)
    calls = 0
    local function island(game, layers, offset)
      grid.slideOffset = clipped and offset or nil
      love.graphics.push()
      if grid.landscape then love.graphics.translate(0, -offset) else love.graphics.translate(offset, 0) end
      board.draw(sheet, game, grid, layers, 0, true, 0)
      love.graphics.pop()
    end
    target:renderTo(function()
      love.graphics.clear(0, 0, 0, 1)
      love.graphics.setScissor(0, 52, width, height - 52)
      island(a, first, distance)
      island(b, second, distance - direction * 12 * grid.cell)
      love.graphics.setScissor()
    end)
    return target:newImageData():getString(), calls
  end
  local full, visible = 0, 0
  local function compare(step, direction)
    local distance = direction * step / 33 * 12 * grid.cell
    local direct, all = picture(distance, false, direction)
    local actual, drawn = picture(distance, true, direction)
    if #direct ~= width * height * scale * scale * 4 or actual ~= direct then
      print("Clipped island differs", width, scale, step, direction, #direct, #actual)
      os.exit(1)
    end
    full, visible = full + all, visible + drawn
  end
  for _, step in ipairs({ 0, 9, 16, 32 }) do compare(step, 1) end
  print("Crossing sprite draws, width, density, full and clipped", width, scale, full, visible)
  if scale == 1 then
    full, visible = 0, 0
    for step = 0, 32 do compare(step, 1); compare(step, -1) end
    print("Both directions, 66 frames, full and clipped", full, visible)
  else
    compare(22, -1)
  end
  atlas.draw, grid.crossing, grid.slideOffset = draw, nil, nil
  return visible < full
end

-- Track real texture creation during the opening route and on the first
-- lookup of optional artwork in both orientations.
local function openingSheet()
  local replay = require("../game/puzzle/level_replay")
  local image, loads, pages, move = love.graphics.newImage, 0, {}, -1
  love.graphics.newImage = function(path, ...)
    local page = type(path) == "string" and path:match("^assets/shovey/sprites/(.+)$")
    if page then
      print("Sprite page and move", page, move)
      if pages[page] then os.exit(1) end
      pages[page], loads = true, loads + 1
    end
    return image(path, ...)
  end
  local sheet, game = atlas.load(), {}
  if loads ~= 1 or not pages["atlas.png"] then os.exit(1) end
  local route = campaign.solutions[1]
  assert(engine.ShoveyLoad(campaign, game, 1))
  local target = love.graphics.newCanvas(192, 320)
  local grid = board.layout(0, 0, 192, 320, false, true)
  target:renderTo(function()
    for step = 0, #route do
      move = step
      if step > 0 then replay.action(game, route:sub(step, step)) end
      board.draw(sheet, game, grid, board.layers(game, step / 30, false), 0, true, step / 30)
    end
  end)
  print("Opening win moves and sprite pages", game.moves, loads)
  if not game.won or game.moves ~= 51 or loads ~= 2 or not pages["terrain-edges.png"] then os.exit(1) end
  for _, wide in ipairs({ false, true }) do
    target:renderTo(function()
      atlas.draw(sheet, "skin-8-player-down", wide, 0, 0, 64, 64)
      atlas.draw(sheet, "moss-edge-0", wide, 64, 0, 64, 64)
    end)
    if loads ~= 3 or not pages["login-skins.png"] then os.exit(1) end
  end
  love.graphics.newImage = image
  return sheet
end

function love.load()
  assert(love.filesystem.setSource("."))
  local sheet, view, game = openingSheet(), {}, {}
  assert(engine.ShoveyLoad(campaign, game, 1))
  local puzzle = fixture.board(13)
  puzzle.ground[14], puzzle.ground[15], puzzle.ground[16] = 18, 18, 7
  puzzle.objects[26], puzzle.objects[27] = 9, 9
  local problems = 0
  local directory = os.getenv("SHOVEY_DENSITY_OUTPUT")
  for _, size in ipairs({ {392, 788}, {788, 392} }) do
    local w, h = size[1], size[2]
    local grid = board.layout(8, 52, w - 16, h - 60, w > h, true)
    view.width, view.height, view.grid, view.landscape = w, h, grid, grid.landscape
    local layers = board.layers(game, 0, grid.landscape)
    for at = 0, grid.columns * grid.rows - 1 do
      local x, y = board.cellPosition(grid, at)
      assert(board.cellAt(grid, x + grid.cell / 2, y + grid.cell / 2) == at)
    end
    for _, scale in ipairs({ 2.75, 2, 1 }) do
      local target = love.graphics.newCanvas(w, h, { dpiscale = scale })
      local draws, draw = 0, love.graphics.draw
      love.graphics.draw = function(image, ...)
        if (view.boardFrame and image == view.boardFrame.image) or (sheet.kept and image == sheet.kept.terrain) then
          draws = draws + 1
        end
        draw(image, ...)
      end
      local function render(cached, state, sprites, ready, merged)
        target:renderTo(function()
          love.graphics.clear(1, 1, 1, 1)
          view.edge = not cached
          local frame = play.surround(view, nil, nil, nil, merged)
          sprites.changes = cached and 0 or nil
          board.draw(sheet, state, grid, sprites, 0, true, 0, nil, nil, nil, ready, frame)
        end)
        return target:newImageData():getString()
      end
      local expected = render(false, game, layers)
      local newCanvas, allocations = love.graphics.newCanvas, 0
      love.graphics.newCanvas = function(...)
        allocations = allocations + 1
        return newCanvas(...)
      end
      local getCanvas, newQuad = love.graphics.getCanvas, love.graphics.newQuad
      local queries, quads = 0, 0
      love.graphics.getCanvas = function() queries = queries + 1; return getCanvas() end
      love.graphics.newQuad = function(...) quads = quads + 1; return newQuad(...) end
      draws = 0
      local first = render(true, game, layers, nil, true)
      love.graphics.newCanvas, love.graphics.newQuad = newCanvas, newQuad
      print("Cold combined quads and target queries", quads, queries)
      if quads ~= 0 or queries ~= 1 then problems = problems + 1 end
      print("Cold combined canvases and backdrop draws", allocations, draws)
      if allocations ~= 1 or draws ~= 1 then problems = problems + 1 end
      assert(first == expected, "cold combined terrain differs")
      local actual = render(true, game, layers)
      if directory and scale == 2.75 then
        local out = assert(io.open(directory .. "/board-" .. w .. ".png", "wb"))
        out:write(target:newImageData():encode("png"):getString())
        out:close()
      end
      local same = expected == actual
      local stable = actual == render(true, game, layers)
      local _, _, qw, qh = sheet.kept.region:getViewport()
      local dpi = sheet.kept.terrain:getDPIScale()
      local combined = render(true, game, layers, nil, true)
      assert(combined == actual, "combined backdrop differs")
      draws, queries = 0, 0
      assert(render(true, game, layers, nil, true) == actual, "warm combined backdrop differs")
      love.graphics.getCanvas = getCanvas
      print("Warm backdrop draws and target queries", draws, queries)
      if queries ~= 1 then problems = problems + 1 end
      assert(draws == 1)
      -- Repainting the surround overwrites the terrain even with unchanged layers.
      view.boardFrame.terrainOwner = nil
      assert(render(true, game, layers, nil, true) == actual, "a repainted surround lost the terrain")
      love.graphics.draw = draw
      local targets = board.layers(puzzle, 0, grid.landscape)
      for _, ready in ipairs({ false, true, false }) do
        local direct = render(false, puzzle, targets, ready)
        assert(direct == render(true, puzzle, targets, ready, true), "crate targets or house glow differ")
      end
      -- Animated sensors can sit above a static floor or ground. Compare a
      -- warm tick to the same state drawn directly, including overlapping layers.
      local sensors = fixture.board(13)
      sensors.ground[50], sensors.decorations[51] = 22, 24
      sensors.ground[52], sensors.decorations[52] = 41, 42
      sensors.ground[53], sensors.decorations[53] = 18, 22
      local animated = board.layers(sensors, 0, grid.landscape)
      board.animate(animated, sensors, 0.3, grid.landscape)
      local reference = render(false, sensors, animated, false)
      board.animate(animated, sensors, 0, grid.landscape)
      render(true, sensors, animated, false, true)
      board.animate(animated, sensors, 0.3, grid.landscape)
      local spriteDraw, count = atlas.draw, 0
      atlas.draw = function(...) count = count + 1; spriteDraw(...) end
      local warm = render(true, sensors, animated, false, true)
      atlas.draw = spriteDraw
      print("Warm sensor frame, individual draws including player", count)
      assert(reference == warm, "sensor layers differ")
      if count ~= 6 then problems = problems + 1 end
      -- Classic 107 has 32 lava cells. Keep the shoreline, corners and
      -- overlaid sprites identical through the complete cycle and wrap.
      local island = {}
      assert(engine.ShoveyLoad(campaign, island, 107))
      local lava = board.layers(island, 0, grid.landscape)
      local calls, individual = 0, 0
      for _, time in ipairs({ 0, 0.7, 1.4, 2.1, 2.7 }) do
        board.animate(lava, island, time, grid.landscape)
        local direct = render(false, island, lava, false)
        assert(render(true, island, lava, false, true) == direct, "lava phase differs")
        love.graphics.draw = function(...) calls = calls + 1; draw(...) end
        atlas.draw = function(source, name, ...)
          if name:sub(1, 10) == "lava-edge-" then individual = individual + 1 end
          spriteDraw(source, name, ...)
        end
        local repeated = render(true, island, lava, false, true)
        love.graphics.draw, atlas.draw = draw, spriteDraw
        assert(repeated == direct, "steady lava frame differs")
      end
      print("Five warm Level 107 frames, total draws and individual lava draws", calls, individual)
      if individual ~= 0 or calls > 55 then problems = problems + 1 end
      -- A separate board must never clear the shared frame when changing layers.
      assert(render(true, game, layers) == expected, "standalone terrain differs")
      assert(sheet.kept.terrain ~= view.boardFrame.image)
      assert(render(true, game, layers, nil, true) == expected, "return to combined terrain differs")
      if not crossing(sheet, grid, target, w, h, scale) then problems = problems + 1 end
      if not same or not stable then problems = problems + 1 end
      print(string.format("%dx%d @ %.3f grid %dx%d cached %.2fx%.2f identical=%s stable=%s", w, h, scale,
        grid.columns * grid.cell, grid.rows * grid.cell, qw / dpi, qh / dpi, tostring(same), tostring(stable)))
    end
  end
  if problems > 0 then os.exit(1) end
  if os.getenv("SHOVEY_BACKDROP_SAMPLES") == "1" then require("../tools/bench/backdrop")(sheet, game) end
  love.event.quit()
end
