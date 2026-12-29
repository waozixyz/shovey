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
      local function render(cached, state, sprites, ready)
        target:renderTo(function()
          love.graphics.clear(1, 1, 1, 1)
          view.edge = not cached
          play.surround(view)
          sprites.changes = cached and 0 or nil
          board.draw(sheet, state, grid, sprites, 0, true, 0, nil, nil, nil, ready)
        end)
        return target:newImageData():getString()
      end
      local expected, actual = render(false, game, layers), render(true, game, layers)
      if directory and scale == 2.75 then
        local out = assert(io.open(directory .. "/board-" .. w .. ".png", "wb"))
        out:write(target:newImageData():encode("png"):getString())
        out:close()
      end
      local same = expected == actual
      local stable = actual == render(true, game, layers)
      local targets = board.layers(puzzle, 0, grid.landscape)
      for _, ready in ipairs({ false, true, false }) do
        local direct = render(false, puzzle, targets, ready)
        assert(direct == render(true, puzzle, targets, ready), "crate targets or house glow differ")
      end
      if not same or not stable then problems = problems + 1 end
      local _, _, qw, qh = sheet.kept.region:getViewport()
      local dpi = sheet.kept.terrain:getDPIScale()
      print(string.format("%dx%d @ %.3f grid %dx%d cached %.2fx%.2f identical=%s stable=%s", w, h, scale,
        grid.columns * grid.cell, grid.rows * grid.cell, qw / dpi, qh / dpi, tostring(same), tostring(stable)))
    end
  end
  if problems > 0 then os.exit(1) end
  love.event.quit()
end
