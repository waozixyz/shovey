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
  newSpriteBatch = function() return { clear = noop, add = noop, set = noop, getCount = function() return 1 end } end } }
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
-- Every fish frame spans two sensor ticks. A fish-only board never needs
-- to look up its floor, ground or decoration sprites during animation.
local reads = 0
local original = {}
for layer = 1, 4 do
  local sprites = layers[layer]
  original[layer] = sprites
  layers[layer] = setmetatable({}, {
    __index = function(_, cell) reads = reads + 1; return sprites[cell] end,
    __newindex = function(_, cell, value) sprites[cell] = value end,
  })
end
for tick = 1, 8 do
  board.animate(layers, game, tick / 10, false)
  assert(original[4][at] == board.KindSprite(game, game.ground[at], at, tick / 10, false))
end
for layer = 1, 4 do layers[layer] = original[layer] end
print("Fish sprite lookups over eight sensor ticks", reads, #layers.animated)
assert(reads <= 4 * #layers.animated)
local emptyReads = 0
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
    local sprites = layers[4]
    if step > 0 then
      layers[4] = setmetatable({}, { __index = function(_, cell)
        if not sprites[cell] then emptyReads = emptyReads + 1 end
        return sprites[cell]
      end })
    end
    board.draw(sheet, game, grid, layers, 0, true, step / 5)
    layers[4] = sprites
    local x, y = board.cellPosition(grid, at)
    assert(fish and fish[1] == layers[4][at] and fish[2] == x and fish[3] == y)
  end
  print("Fish step, retained layers, warm draws", step, sheet.kept.painted, draws)
  assert(sheet.kept.painted >= 2 and paints == 1)
end
print("Empty object cells read when drawing four fish steps", emptyReads)
-- Only the cell that the fish left is looked at.
assert(emptyReads == 4)
-- Fixed targets and a closed home stay below moving boxes. Opening the
-- home must bring back the animated glow, including after undo.
local puzzle = require("./test_support").board(13)
puzzle.ground[14], puzzle.ground[15], puzzle.ground[16] = 18, 18, 7
puzzle.objects[26], puzzle.objects[27] = 9, 9
local marks, sparks, homes = 0, 0, 0
love.graphics.rectangle = function() marks = marks + 1 end
love.graphics.circle = function() sparks = sparks + 1 end
atlas.draw = function(_, name) if name == "tile-7" then homes = homes + 1 end end
layers = board.layers(puzzle, 0, false, walls)
layers.changes = 0
local function frame(ready, now)
  board.draw(sheet, puzzle, grid, layers, 0, true, now, nil, nil, nil, ready)
end
frame(false, 0)
assert(marks == 18 and homes == 1 and sparks == 0)
marks, homes = 0, 0
for i = 1, 60 do frame(false, i / 60) end
print("60 closed-home frames, target rectangles and house draws", marks, homes)
assert(marks == 0 and homes == 0 and sparks == 0)
frame(true, 2)
frame(true, 2.1)
assert(sparks == 8 and homes == 2)
frame(false, 3)
frame(false, 3.1)
-- The closed home below the glow needs no new paint.
assert(sparks == 8 and homes == 2)
-- Keep order across multiple edits before the next draw, including removals.
for _, change in ipairs({ {26, 33}, {27, 19}, {33, 23}, {19, 0} }) do
  local before = rules.ShoveyCopy(puzzle)
  puzzle.objects[change[1]], puzzle.objects[change[2]] = 0, 9
  assert(board.afterMove(layers, before, puzzle, 4, false, walls))
end
frame(false, 4)
local order, placed = layers.objectCells, 0
assert(#order == 2 and order[1] == 0 and order[2] == 23)
for cell in pairs(sheet.kept.objects) do
  assert(cell == 0 or cell == 23)
  placed = placed + 1
end
assert(placed == 2)
os.exit(0)
