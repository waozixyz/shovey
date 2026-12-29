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
  local toolbar, builds = play.toolbar, 0
  play.toolbar = function(...) builds = builds + 1; toolbar(...) end
  player.edge = { previous = player.game, crossedAt = 0, direction = 2 }
  player.boardFrame.terrainOwner = {}
  local x, y, draws = 0, 0, 0
  love.graphics.push, love.graphics.pop, love.graphics.setScissor = noop, noop, noop
  love.graphics.translate = function(dx, dy) x, y = x + dx, y + dy end
  board.draw = function(_, _, shown)
    assert(math.abs(shown.slideOffset - (shown.landscape and -y or x)) < 0.001)
    draws = draws + 1
  end
  for i = 0, 32 do
    player.targets, player.now, x, y = {}, i / 60, 0, 0
    player.edge.direction = i % 2 == 0 and 2 or 0
    play.draw(player)
    assert(grid.slideOffset == nil)
    assert(#player.targets == 2 and player.targets[1].action == levels)
  end
  assert(draws == 66)
  play.toolbar, player.edge, board.draw = toolbar, nil, noop
  print("Toolbar builds in 33 crossing frames", builds)
  assert(builds == 1)
  player.targets[1].action()
  assert(player.page == "levels")
  player:back()
  assert(player.page == "play" and #player.history == 0)
  player:open("profile")
  assert(player.page == "play")
end
print("Mini board draws its level number and exactly Levels and Restart in both orientations")
local effects = require("../game/play/board_effects")
local idleCalls, emptyGlides = 0, 0
local glides = effects.glides
effects.glides = function(state, now)
  if not next(state.glides) then emptyGlides = emptyGlides + 1 end
  return glides(state, now)
end
local watched = {
  { effects, "playerPose" }, { effects, "draw" },
  { play, "retryRewards" }, { play, "saveStep" },
  { require("../game/play/finale"), "update" }, { require("../game/shop/collectibles"), "available" },
}
for _, entry in ipairs(watched) do
  local fn = entry[1][entry[2]]
  entry[3] = fn
  entry[1][entry[2]] = function(...) idleCalls = idleCalls + 1; return fn(...) end
end
player.loaded, player.now = true, 0
player.completionPath = { level = 1, owner = "" }
for i = 1, 120 do
  love.update(1 / 60)
  player.targets = {}
  play.draw(player)
end
assert(player.effects and player.effects.nextAnimal, "opening animals still need their scheduled updates")
player.effects, player.layers, player.now, player.tickAt = nil, nil, 0, 1
assert(engine.ShoveyLoad(player.campaign, player.game, 1))
player.completionPath = nil
for _, entry in ipairs(watched) do entry[1][entry[2]] = entry[3] end
effects.glides = glides
print("Idle feature calls and empty glides during animal updates", idleCalls, emptyGlides)
assert(idleCalls == 0 and emptyGlides == 0)
local hints = require("../game/guide/hints")
local rules = require("../game/puzzle/rules")
local same, scans = hints.same, 0
hints.same = function(...) scans = scans + 1; return same(...) end
player.hint = { target = rules.ShoveyCopy(player.game), accepted = true, focus = player.game.player }
local function frame(now)
  player.now, player.targets = now, {}
  play.draw(player)
end
local original, calls = {}, 0
for _, method in ipairs({ "active", "playerPose", "glides", "draw" }) do
  local fn = effects[method]
  original[method] = fn
  effects[method] = function(...) calls = calls + 1; return fn(...) end
end
for i = 1, 120 do frame(i / 60) end
print("Effect calls on 120 idle Level 1 frames", calls)
assert(calls == 0)
-- Draw two frames per move along the opening route. The winning step
-- switches to the result screen and is checked by the win tests.
local route = player.campaign.solutions[1]
local walking = { campaign = player.campaign, game = {}, mini = true, muted = true,
  width = player.width, height = player.height, page = "play", rewards = { chest = 0 } }
assert(engine.ShoveyLoad(walking.campaign, walking.game, 1) and #route == 51)
for i = 1, #route - 1 do
  walking.now = i / 30
  play.act(walking, tonumber(route:sub(i, i)))
  for j = 0, 1 do
    walking.now, walking.targets = i / 30 + j / 60, {}
    play.draw(walking)
  end
end
print("Effect calls across the first 50 moves", calls, walking.game.moves)
assert(walking.game.moves == 50 and calls == 0)
-- No animation state is needed to show shooter warnings or the aiming line.
local overlays = 0
effects.draw = function() overlays = overlays + 1 end
player.game.noShooters = false
frame(2.1)
player.game.noShooters, player.game.powers = true, rules.SHOVEY_AMMO
frame(2.2)
player.game.powers = 0
assert(overlays == 2)
player.effects = { list = {}, glides = {}, portal = { at = player.game.player, start = 2.3 } }
local shownPose
board.draw = function(_, _, _, _, _, _, _, _, pose) shownPose = pose end
frame(2.34)
assert(overlays == 2 and shownPose and math.abs(shownPose.width - 0.5) < 0.001)
player.effects.portal = nil
player.effects.list[1] = { kind = "charge", start = 2.35, duration = 0.65 }
player.effects.glides[10] = { from = 9, start = 2.35 }
frame(2.5)
assert(overlays == 3 and not shownPose and player.effects.glides[10].progress > 0)
player.effects.list = {}
player.effects.shock = 2.51
frame(2.82)
assert(overlays == 4 and shownPose and not player.effects.glides[10])
player.effects, board.draw = nil, noop
for method, fn in pairs(original) do effects[method] = fn end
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
-- The normal toolbar also keeps the count between wallet changes.
local store = require("./shop_storage_fixture").new()
local shop = require("../game/shop/shop_state")
local bank, calculations, count = shop.hintBankFor, 0, nil
shop.hintBankFor = function(plan) calculations = calculations + 1; return bank(plan) end
play.surround = function(_, _, _, value) count = value end
player.mini, player.chest, player.offerControls = false, { hints = 2 }, true
for i = 1, 120 do frame(5 + i / 60); assert(count == 5) end
print("Toolbar bank calculations over 120 frames", calculations)
assert(calculations == 1)
player.chest.hints = 3
frame(8)
assert(count == 6 and shop.hintUse(1))
frame(9)
assert(count == 5)
player.game.level = 2
frame(10)
assert(count == 6 and shop.hintReward(2))
frame(11)
assert(count == 7)
store.owner = store.a
frame(12)
assert(count == 6)
store.owner = nil
frame(13)
assert(count == 0)
store.owner = ""
frame(14)
assert(count == 7)
-- The normal direction pad keeps its geometry but updates feedback live.
local orientation = require("../game/ui/orientation")
local direction, calls = orientation.BoardEngineDirection, 0
orientation.BoardEngineDirection = function(...)
  calls = calls + 1
  return direction(...)
end
local fills = {}
theme.box = function(x, y, w, h, fill, edge)
  if edge == 0xffd17c then fills[#fills + 1] = fill end
end
player.pad = true
for _, size in ipairs({ { 390, 600 }, { 800, 425 }, { 320, 560 } }) do
  player.width, player.height = size[1], size[2]
  player.mouseX, player.mouseY, player.gesture = nil, nil, nil
  calls = 0
  for i = 1, 120 do frame(15 + i / 60) end
  print("Pad direction mappings over 120 frames", calls)
  assert(calls == 4)
  local pad = player.padBounds
  assert(pad.x == 16 and pad.y + pad.size == player.height - 16)
  player.mouseX, player.mouseY = pad.x + pad.size / 6, pad.y + pad.size / 2
  fills = {}
  frame(18)
  assert(player.padHover and fills[1] == 0x72508d and #fills == 4)
  player.gesture = { direction = direction(0, player.grid.landscape) }
  fills = {}
  frame(19)
  assert(pad == player.padBounds and fills[1] == 0x211430)
  play.move(player, pad.x + pad.size / 2, pad.y + pad.size / 2)
  assert(player.gesture.outside)
end
orientation.BoardEngineDirection = direction
os.exit(0)
