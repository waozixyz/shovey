local fixture = require("./test_support")
local atlas = require("../game/ui/sprite_atlas")
local board = require("../game/play/shovey_board")
local engine = require("../game/puzzle/engine")
local locales = require("../game/i18n/locales")
local play = require("../game/play/shovey_view")
local player = require("../game/player")
local theme = require("../game/ui/shovey_theme")

local function noop() end
love.filesystem = { read = function(name) if name == "language" then return "en" end end }
love.graphics = {
  getCanvas = noop, circle = noop, line = noop, polygon = noop, rectangle = noop, setColor = noop, setLineWidth = noop,
  getDPIScale = function() return 1 end,
  newCanvas = function(width, height)
    assert(width == player.width and height == player.height)
    return { getDPIScale = love.graphics.getDPIScale, setFilter = noop, renderTo = function(_, paint) paint() end }
  end,
  newQuad = function(x, y, w, h) return { x, y, w, h } end,
  draw = noop,
}
atlas.draw, board.draw = noop, noop
function theme.art(path, x, y, width, height, cover)
  local orientation = height > width and "portrait" or "landscape"
  assert(path == "assets/player/shovey-" .. orientation .. ".jpg")
  assert(x == 0 and y == 0 and width == player.width and height == player.height and cover)
end
local labels = {}
function theme.text(label) labels[label] = true end
locales.load()
player.campaign = fixture.campaign()
player.game = {}
assert(engine.ShoveyLoad(player.campaign, player.game, 1))
player.progress = { unlocked = 1, completed = {} }
player.mini, player.page = true, "play"
player.rewards = { chest = 0 }
for _, size in ipairs({ { 390, 600 }, { 800, 425 } }) do
  player.width, player.height = size[1], size[2]
  player.targets, labels = {}, {}
  play.draw(player)
  assert(labels["Level 1 / 175"] and labels.Levels and labels.Restart)
  assert(#player.targets == 2 and player.targets[1].id == "Levels" and player.targets[2].id == "Restart")
  for _, label in ipairs({ "Profile", "Back", "Help", "Play", "Mute", "Unmute" }) do assert(not labels[label]) end
  local grid, levels = player.grid, player.targets[1].action
  grid.crossing, player.targets = true, {}
  play.draw(player)
  assert(player.grid == grid and not grid.crossing and player.targets[1].action == levels)
  assert(grid.landscape == (player.width > player.height))
  player.targets[1].action()
  assert(player.page == "levels")
  player:back()
  assert(player.page == "play" and #player.history == 0)
  player:open("profile")
  assert(player.page == "play")
end
print("Mini board draws its level number and exactly Levels and Restart in both orientations")
local hints = require("../game/guide/hints")
local rules = require("../game/puzzle/rules")
local same, scans = hints.same, 0
hints.same = function(...) scans = scans + 1; return same(...) end
player.hint = { target = rules.ShoveyCopy(player.game), accepted = true, focus = player.game.player }
local function frame(now)
  player.now, player.targets = now, {}
  play.draw(player)
end
for i = 1, 120 do frame(i / 60) end
print("Hint comparisons over 120 idle frames", scans)
assert(scans == 1 and not player.hint.departed)
player.layers = nil
frame(3)
assert(scans == 2 and not player.hint.departed)
for direction = 0, 3 do
  if rules.ShoveyPlainWalk(player.game, direction) then
    play.act(player, direction)
    break
  end
end
frame(4)
assert(scans == 3 and player.hint.departed, "a walk must dismiss the hint on retained terrain")
frame(5)
assert(scans == 3)
os.exit(0)
