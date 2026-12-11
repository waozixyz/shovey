local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local guide = require("../game/guide/guide")
local pip = require("../game/guide/guide_view")
local theme = require("../game/ui/shovey_theme")
local play = require("../game/play/shovey_view")
local board = require("../game/play/shovey_board")
local progress = require("../game/profile/progress")
local locales = require("../game/i18n/locales")

local campaign = fixture.campaign()
local records, writes = { language = "en" }, 0
local function draw() end
local function size() return 16 end
love = {
  filesystem = {
    read = function(name) return records[name] end,
    write = function(name, value)
      records[name], writes = value, writes + 1
      return true
    end,
  },
  graphics = {
    newFont = function()
      return { getHeight = size, getWidth = size, getWrap = function(_, label) return 16, { label } end }
    end,
    newImage = function() return { getWidth = size, getHeight = size, setFilter = draw } end,
    draw = draw, rectangle = draw, setColor = draw, setFont = draw, printf = draw,
  },
}
locales.load()

local function load(level)
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, level))
  return game
end

local function viewFor(game)
  return { game = game, campaign = campaign, progress = progress.ShoveyProgressNew(),
    page = "play", now = 0, width = 400, height = 600, muted = true,
    targets = {}, grid = board.layout(0, 60, 240, 400, false, true) }
end

local view = viewFor(fixture.board(13, 1))
view.game.ground[14] = 7
pip.prepare(view)
assert(view.guide.next == 0, "first board teaches the home square")
pip.acknowledge(view)
assert(not pip.active(view) and writes == 1)
pip.prepare(view)
assert(not pip.active(view), "the home lesson stays seen")

local saved = records["local.guide.seen"]
assert(saved == "G100000001" and guide.decode(saved)[0])
assert(guide.decode("G1zzzzzzzz") == nil and guide.decode("G1000") == nil)
assert(guide.encode(guide.decode(saved)) == saved, "reading invalid records preserves the original record")
local wide = guide.encode({ [0] = true, [32] = true })
assert(#wide == 18 and guide.decode(wide)[0] and guide.decode(wide)[32])

view.game.level = 2
view.game.objects[25], view.game.ground[26] = 9, 18
pip.prepare(view)
assert(view.guide.next == 2)
pip.acknowledge(view)
assert(not pip.active(view) and guide.decode(records["local.guide.seen"])[2])
view.game.level, view.game.moves = 3, 7
view.game.objects[25], view.game.ground[26] = 1, 4
pip.prepare(view)
assert(not pip.active(view), "a lesson leaves an attempt in progress alone")
local secret = viewFor(fixture.board(13, campaign.count + 1))
pip.prepare(secret)
assert(not pip.active(secret), "secret rooms have no campaign lessons")
view.game.lost = true
pip.prepare(view)
assert(view.guide.next == 27)
pip.acknowledge(view)
pip.prepare(view)
assert(not pip.active(view), "restart lesson only appears once")
view.game.level, view.game.moves, view.game.lost = 4, 0, false
pip.prepare(view)
assert(view.guide.next == 1)
pip.acknowledge(view)

view.game.objects[27] = 3
assert(guide.topics(view.game)[26])
view.game.objects[27] = 1
assert(not guide.topics(view.game)[26])
view.game.objects[27], view.game.ground[28] = 9, 64
assert(guide.topics(view.game)[19])
view.game.objects[27] = 0
assert(not guide.topics(view.game)[19])
assert(guide.kind(99) == nil and guide.kind(rules.SHOVEY_TREE) == nil and guide.kind(rules.SHOVEY_FISH) == nil)
local kinds = { 9, 21, 19, 93, 13, 15, 8, 11, 25, 26, 27, 29, 33, 70, 36, 40, 82, 148, 71, 72, 66, 35, 20 }
local topics = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 20, 21, 22, 23, 24, 25 }
for index, kind in ipairs(kinds) do
  assert(guide.kind(kind) == topics[index] and guide.keys[topics[index]], "guide topic for piece " .. kind)
end
assert(guide.kind(104) == 28 and guide.kind(65) == 29)
local before = writes
pip.replay(view)
assert(view.guide.next == 1)
pip.acknowledge(view)
assert(writes == before, "manual replay does not rewrite already seen lessons")
local won = viewFor(view.game)
won.game.won = true
pip.prepare(won)
assert(not pip.active(won), "completed boards have no lessons")

local doors = viewFor(fixture.board(0, 5))
local width = rules.SHOVEY_WIDTH
doors.game.ground[width * 12 + 6] = rules.SHOVEY_DOOR
doors.game.ground[width * 10 + 6] = rules.SHOVEY_DOOR
records["local.guide.seen"] = "G100000001"
pip.prepare(doors)
assert(not pip.active(doors) and doors.guide.waiting)
doors.game.player, doors.game.moves = width * 7 + 6, 4
pip.prepare(doors)
assert(not pip.active(doors))
doors.game.player = width * 8 + 6
pip.prepare(doors)
assert(doors.guide.next == 28 and guide.focus(doors.game, 28) == width * 10 + 6)
pip.acknowledge(doors)
assert(not doors.guide.waiting)
doors.game.player = width * 11 + 6
pip.prepare(doors)
assert(not pip.active(doors))

records["local.guide.seen"] = nil
local tapped = viewFor(load(1))
pip.prepare(tapped)
local start = tapped.game.player
local startWrites = writes
assert(tapped.guide.next == 0)
local moved
for direction = 0, 3 do
  local trial = rules.ShoveyCopy(tapped.game)
  if rules.ShoveyMove(trial, direction) and trial.player == rules.ShoveyNeighbor(start, direction) then
    moved = trial.player
    break
  end
end
assert(moved)
local x, y = board.cellPosition(tapped.grid, moved)
x, y = x + tapped.grid.cell / 2, y + tapped.grid.cell / 2
for _ = 0, #guide.keys do
  if not pip.active(tapped) then break end
  tapped.targets = {}
  pip.draw(tapped, false)
  local nextLesson = tapped.guide.next
  assert(theme.targetAt(tapped, 1, 53).id == "guide-backdrop")
  play.press(tapped, x, y)
  assert(not tapped.gesture and tapped.guide.next == nextLesson)
  play.release(tapped, x, y)
  theme.targetAt(tapped, 1, 53).action()
end
assert(not pip.active(tapped) and writes > startWrites and tapped.game.player == start and tapped.game.moves == 0)
play.press(tapped, x, y)
play.release(tapped, x, y)
assert(tapped.game.player == moved and tapped.game.moves == 1, "ordinary taps move again once Pip closes")

records["local.guide.seen"] = nil
local beginner = viewFor(load(1))
pip.prepare(beginner)
assert(beginner.guide.next == 0)
local experienced = viewFor(load(91))
experienced.progress.unlocked = 91
pip.prepare(experienced)
assert(not pip.active(experienced), "earlier levels seed previously encountered lessons")

local crates = fixture.board(13, 2)
crates.objects[14] = 9
crates.ground[15], crates.objects[15] = 18, 9
crates.ground[16], crates.objects[16] = 18, 1
crates.ground[17] = 18
assert(guide.focus(crates, 2) == 17, "crate focus selects the open goal")
crates.objects[17] = 9
assert(guide.focus(crates, 2) == -1)
crates.ground[17], crates.objects[17] = 0, 0
assert(guide.focus(crates, 2) == -1)
assert(guide.focus(doors.game, 28) == width * 10 + 6)
crates = load(2)
assert(not guide.topics(crates)[2] and guide.focus(crates, 2) == -1, "decorative crates do not advertise a goal")
crates = load(12)
local target = guide.focus(crates, 2)
assert(guide.topics(crates)[2] and target >= 0 and crates.ground[target] == 18 and crates.objects[target] == 0)
print("Pip: first lessons, saved topics, replay, door proximity, taps and crate focus passed")
os.exit(0)
