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

function love.load()
  assert(love.filesystem.setSource("."))
  local sheet, view, game = atlas.load(), {}, {}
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
      view.boardFrame.result = {}
      assert(render(true, game, layers, nil, true) == actual, "result return lost the terrain")
      love.graphics.draw = draw
      local targets = board.layers(puzzle, 0, grid.landscape)
      for _, ready in ipairs({ false, true, false }) do
        local direct = render(false, puzzle, targets, ready)
        assert(direct == render(true, puzzle, targets, ready, true), "crate targets or house glow differ")
      end
      -- A separate board must never clear the shared frame when changing layers.
      assert(render(true, game, layers) == expected, "standalone terrain differs")
      assert(sheet.kept.terrain ~= view.boardFrame.image)
      assert(render(true, game, layers, nil, true) == expected, "return to combined terrain differs")
      if not same or not stable then problems = problems + 1 end
      print(string.format("%dx%d @ %.3f grid %dx%d cached %.2fx%.2f identical=%s stable=%s", w, h, scale,
        grid.columns * grid.cell, grid.rows * grid.cell, qw / dpi, qh / dpi, tostring(same), tostring(stable)))
    end
  end
  if problems > 0 then os.exit(1) end
  if os.getenv("SHOVEY_BACKDROP_SAMPLES") == "1" then require("../tools/bench/backdrop")(sheet, game) end
  love.event.quit()
end
