local board = require("../game/play/shovey_board")
local rules = require("../game/puzzle/rules")
local atlas = require("../game/ui/sprite_atlas")
local fixture = require("./test_support")
local game = fixture.board(14)
local grid = board.layout(0, 0, 192, 320, false, true)
local sheet, pictures = {}, {}
local function skip() end
local paints, canvases = 0, 0
love = { graphics = { setColor = skip, rectangle = skip, draw = skip,
  clear = skip,
  getCanvas = skip, getDimensions = function() return 320, 320 end,
  newQuad = function(x, y, w, h)
    assert(x == grid.x and y == grid.y and w == grid.columns * grid.cell and h == grid.rows * grid.cell)
  end,
  getDPIScale = function() return 1 end,
  newCanvas = function(width, height)
    assert(width == 320 and height == 320)
    canvases = canvases + 1
    return { getDPIScale = love.graphics.getDPIScale, setFilter = skip, renderTo = function(_, paint) paints = paints + 1 paint() end }
  end,
  newSpriteBatch = function() return { add = skip, clear = skip, getCount = function() return 1 end } end } }
atlas.sprite = function() return { image = 1, width = 16, height = 16 } end
atlas.draw = function(_, name, _, x, y) pictures[#pictures + 1] = { name, x, y } end
local layers = board.layers(game, 0, false)
layers.changes = 0
local function draw()
  board.draw(sheet, game, grid, layers, 0, false, 0)
end
draw()
local ground, reads = game.ground, 0
game.ground = setmetatable({}, { __index = function(_, at) reads = reads + 1 return ground[at] end })
draw()
game.ground = ground
assert(reads == 0 and #pictures == 0)
assert(paints == 1 and canvases == 1)
layers.changes = layers.changes + 1
draw()
assert(paints == 2 and canvases == 1)

local sprite, builds = board.PlayerSprite, 0
board.PlayerSprite = function(...)
  builds = builds + 1
  return sprite(...)
end
local function checkPlayer(skin)
  pictures = {}
  board.draw(sheet, game, grid, layers, skin, true, 0)
  local x, y = board.cellPosition(grid, game.player)
  assert(#pictures == 1 and pictures[1][1] == sprite(game, grid.landscape, skin))
  assert(pictures[1][2] == x and pictures[1][3] == y)
end
for i = 1, 120 do checkPlayer(1) end
print("Player sprite names built in 120 frames", builds)
assert(builds == 1)
game.moves, game.direction = 0, 3
checkPlayer(1)
game.moves = 1
checkPlayer(1)
game.direction = 0
checkPlayer(1)
game.powers = rules.SHOVEY_CHARGED
checkPlayer(1)
checkPlayer(0)
game.powers, game.moves = 0, 0
assert(paints == 2 and canvases == 1)
local portrait = grid
grid = board.layout(0, 0, 320, 320, true, true)
checkPlayer(0)
grid = portrait
checkPlayer(0)
assert(paints == 4 and canvases == 1)
board.PlayerSprite = sprite
pictures = {}

local before = rules.ShoveyCopy(game)
for at = 14, 22 do game.ground[at] = rules.SHOVEY_BOAT end
assert(board.afterMove(layers, before, game, 0, false, {}) == nil)
for _, sideways in ipairs({ false, true }) do
  grid = board.layout(0, 0, 320, 320, sideways, true)
  layers = board.layers(game, 0, sideways)
  layers.changes = 0
  pictures = {}
  draw()
  assert(#pictures == 16)
  for i = 1, 8 do
    local boat, wake = pictures[i * 2 - 1], pictures[i * 2]
    local x, y = board.cellPosition(grid, 13 + i)
    assert(boat[1] == "boat-big" and boat[2] == x and boat[3] == y - 2 * grid.cell)
    assert(wake[1] == "boat-wake-0" and wake[2] == boat[2] and wake[3] == boat[3])
  end
  pictures = {}
  board.draw(sheet, game, grid, layers, 0, true, 0.3, 1)
  assert(#pictures == 18 and pictures[1][1] == "boat-big")
  assert(pictures[2][1] == board.PlayerSprite(game, sideways, 0))
  assert(pictures[3][1] == "boat-big-hull" and pictures[4][1] == "boat-wake-3")
end
assert(paints == 6 and canvases == 1)
print("Boat layers passed stationary, sailing, terrain change and eight-boat limit checks")
os.exit(0)
