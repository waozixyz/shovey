local board = require("../game/play/shovey_board")
local atlas = require("../game/ui/sprite_atlas")
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local campaign = require("./test_support").campaign()
local grid = board.layout(8, 52, 464, 760, false, true)
local sheet, game, walls = {}, {}, {}
local paints, draws, fish = 0, 0, nil
local function noop() end
love = { graphics = { getCanvas = noop, setColor = noop, clear = noop, newQuad = noop,
  draw = function() draws = draws + 1 end, getDPIScale = function() return 1 end,
  getDimensions = function() return 480, 820 end,
  newCanvas = function() return { getDPIScale = love.graphics.getDPIScale, setFilter = noop,
    renderTo = function(_, paint) paints = paints + 1; paint() end } end,
  newSpriteBatch = function() return { clear = noop, add = noop, getCount = function() return 1 end } end } }
atlas.sprite = function() return { image = 1, width = 16, height = 16 } end
atlas.draw = function(_, name, _, x, y)
  draws = draws + 1
  if name:find("fish-", 1, true) then fish = { name, x, y } end
end
assert(engine.ShoveyLoad(campaign, game, 1))
local layers = board.layers(game, 0, false, walls)
layers.changes = 0
local at = layers.animated[1]
assert(rules.ShoveyFish(game.ground[at]))
for step = 0, 4 do
  if step > 0 then
    local to = rules.ShoveyAnimalStep(game, at, step)
    assert(to >= 0)
    board.afterAnimals(layers, { [to] = at }, game, step / 5, false, walls)
    at = to
  end
  board.animate(layers, game, step / 5, false)
  for frame = 1, 2 do
    draws, fish = 0, nil
    board.draw(sheet, game, grid, layers, 0, true, step / 5)
    local x, y = board.cellPosition(grid, at)
    assert(fish and fish[1] == layers[4][at] and fish[2] == x and fish[3] == y)
  end
  print("Fish step, retained layers, warm draws", step, sheet.kept.painted, draws)
  assert(sheet.kept.painted >= 2 and paints == 1)
end
os.exit(0)
