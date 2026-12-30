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
local wraps = 0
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
      return { getHeight = size, getWidth = size, getWrap = function(_, label) wraps = wraps + 1; return 16, { label } end }
    end,
    newImage = function() return { getWidth = size, getHeight = size, setFilter = draw } end,
    draw = draw, rectangle = draw, setColor = draw, setFont = draw, printf = draw,
    push = draw, pop = draw, translate = draw, getDPIScale = function() return 1 end,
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
local focus = guide.focus
guide.focus = function() error("idle guide rescanned the board") end
for i = 1, 60 do pip.prepare(doors) end
guide.focus = focus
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
local firstWrap = wraps
for frame = 1, 60 do
  tapped.now, tapped.targets = frame / 60, {}
  pip.draw(tapped, false)
end
local steady = wraps - firstWrap
tapped.width, tapped.targets = 370, {}
pip.draw(tapped, true)
assert(wraps == firstWrap + steady + 1)
assert(locales.select("de"))
tapped.targets = {}
pip.draw(tapped, true)
assert(wraps == firstWrap + steady + 2)
assert(locales.select("en"))
tapped.width = 400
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
  local area = tapped.guide.highlight
  guide.focus = function() error("idle guide draw rescanned the board") end
  tapped.targets, tapped.now = {}, tapped.now + 0.1
  pip.draw(tapped, false)
  guide.focus = focus
  assert(tapped.guide.highlight == area)
  tapped.layers = { changes = 0 }
  for step = 1, 3 do
    if step == 2 then tapped.layers.changes = 1 end
    if step == 3 then tapped.layers.steps = 1 end
    tapped.targets = {}
    pip.draw(tapped, false)
    assert(tapped.guide.highlight ~= area)
    area = tapped.guide.highlight
  end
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
local classify, checks = rules.ShoveyShooter, 0
local actors = rules.ShoveyCheckActors
rules.ShoveyCheckActors = function() error("guide indexed actors on an earlier board") end
rules.ShoveyShooter = function(kind) checks = checks + 1; return classify(kind) end
pip.prepare(experienced)
rules.ShoveyCheckActors = actors
local preparedChecks = checks
guide.topics(experienced.game)
assert(checks == preparedChecks, "reclassified a known level")
rules.ShoveyShooter = classify
print("Guide wraps in 60 frames, shooter tests while preparing level 91", steady, checks)
assert(steady == 1)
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

local function lesson(game, topic)
  local teaching = viewFor(game)
  teaching.guide = { level = game.level, seen = { [0] = true }, pending = { [topic] = true }, next = topic }
  return teaching
end

-- The lesson closes in the frame after the picture of its step.
local function act(view, direction)
  play.act(view, direction)
  play.finishStep(view)
end

local lever = fixture.board(13, 1)
lever.ground[12], lever.ground[14], lever.ground[15] = 12, rules.SHOVEY_LEVER, rules.SHOVEY_GATE
local learning = lesson(lever, 5)
local noActionWrites = writes
act(learning, 0)
assert(learning.guide.next == 5 and writes == noActionWrites, "a blocked move does not finish a lesson")
act(learning, 3)
act(learning, 1)
assert(learning.guide.next == 5 and not learning.guide.seen[5], "unrelated walking keeps the lever lesson open")
act(learning, 2)
assert(rules.ShoveyGateOpen(learning.game, 15) and learning.game.player == 13 and learning.game.moves == 3)
assert(not pip.active(learning) and learning.guide.seen[5], "using the lever dismisses its lesson without a tap")
assert(guide.decode(records["local.guide.seen"])[5], "automatic completion is saved")
local reloaded = viewFor(fixture.board(13, 1))
reloaded.game.ground[14] = rules.SHOVEY_LEVER
pip.prepare(reloaded)
assert(not pip.active(reloaded), "a completed lever lesson stays complete after reloading")
pip.replay(learning)
assert(learning.guide.pending[5])
pip.acknowledge(learning)
assert(learning.guide.next == 5, "automatic completion still allows an explicit guide replay")
act(learning, 2)
assert(not pip.active(learning), "replayed advice also follows the mechanic action")

for color = 1, 3 do
  local colored = fixture.board(13, 1)
  colored.ground[14] = 108 + (color - 1) * 3
  local teaching = lesson(colored, 5)
  act(teaching, 2)
  assert(not pip.active(teaching) and guide.decode(records["local.guide.seen"])[5])
end

local tasks = {
  { topic = 1, object = 1, ground = 4 },
  { topic = 2, object = 9, ground = 18 },
  { topic = 4, object = 19, ground = 0, extra = 19 },
  { topic = 6, object = 9, ground = 13 },
  { topic = 7, object = 1, ground = 15 },
  { topic = 19, object = 9, ground = 64 },
}
for _, task in ipairs(tasks) do
  local game = fixture.board(13, 1)
  game.objects[14], game.ground[15], game.objects[16] = task.object, task.ground, task.extra or 0
  local teaching = lesson(game, task.topic)
  act(teaching, 2)
  assert(not pip.active(teaching) and teaching.guide.seen[task.topic], "task demonstration completes topic " .. task.topic)
  if task.topic == 7 then assert(not teaching.guide.seen[1], "painting a ball does not complete its hole lesson") end
end
local unfinished = fixture.board(13, 1)
unfinished.objects[14], unfinished.ground[17] = 9, 18
local teaching = lesson(unfinished, 2)
act(teaching, 2)
assert(teaching.guide.next == 2 and not teaching.guide.seen[2], "moving a crate without reaching its mark is not completion")
local fruit = fixture.board(13, 1)
fruit.ground[14] = 21
teaching = lesson(fruit, 3)
act(teaching, 2)
assert(not pip.active(teaching) and teaching.game.player == 14 and teaching.game.ground[14] == 0)
local pending = lesson(fixture.board(13, 1), 0)
pending.game.ground[14] = rules.SHOVEY_LEVER
pending.guide.pending[5] = true
act(pending, 2)
assert(pending.guide.next == 0 and not pending.guide.pending[5] and pending.guide.seen[5],
  "demonstrating a queued mechanic completes it without dismissing an unrelated lesson")
local lost = rules.ShoveyCopy(fruit)
lost.lost = true
assert(next(guide.completed(fruit, lost)) == nil, "a failed action does not complete a lesson")
-- Keep the cell-by-cell lesson rules as the reference for the campaign.
local function referenceTopics(game)
  local found, colors = { [0] = true }, {}
  local count, crate, mark, water = 0, false, false, false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local floor, object = game.ground[at], game.objects[at]
    local a, b = guide.kind(floor), guide.kind(object)
    if a then found[a] = true end
    if b then found[b] = true end
    if guide.abyss(game, at) then found[29] = true end
    local color = rules.ShoveyBallColor(object)
    if color > 0 and not colors[color] then colors[color], count = true, count + 1 end
    crate, mark, water = crate or object == 9, mark or floor == 18, water or floor == 64
  end
  found[2], found[19], found[26] = found[2] and mark, crate and water, count > 1
  return found
end

local classifyPiece, lookups = guide.kind, 0
assert(not rules.ShoveyReadLayers("") and not rules.ShoveyReadLayers(fixture.hex({})))
for level = 1, campaign.count do
  local game = load(level)
  local earlier = assert(rules.ShoveyReadLayers(campaign.boards[level]))
  assert(rules.ShoveySameCells(game, earlier) and earlier.player == game.player)
  local expected = referenceTopics(game)
  guide.kind = function(kind) lookups = lookups + 1; return classifyPiece(kind) end
  local actual = guide.topics(earlier)
  guide.kind = classifyPiece
  local stored = guide.levelTopics(campaign.boards[level])
  for topic = 0, #guide.keys do
    assert(expected[topic] == actual[topic] and actual[topic] == stored[topic], level .. "/" .. topic)
    assert(guide.teaches(campaign.boards[level], topic) == (expected[topic] == true), level .. "/" .. topic)
  end
end
print("Campaign guide lookups", lookups)
assert(lookups < campaign.count * 40)

-- A walk past a swimming fish keeps the same lessons. A mechanic action
-- or a reload into the same game table can introduce new ones.
local opening = viewFor(load(1))
opening.rewards = { campaign = 1 }
pip.prepare(opening)
while pip.active(opening) do pip.acknowledge(opening) end
local fishMoved = false
for at = 0, rules.SHOVEY_CELLS - 1 do
  if rules.ShoveyFish(opening.game.ground[at]) then
    fishMoved = rules.ShoveyAnimalStep(opening.game, at, 0) >= 0
    break
  end
end
assert(fishMoved)
local inspect, scans = guide.topics, 0
guide.topics = function(game) scans = scans + 1; return inspect(game) end
for action in campaign.solutions[1]:gmatch(".") do act(opening, tonumber(action)) end
guide.topics = inspect
print("Extra guide scans across opening walks and exit", scans)
assert(opening.game.won and scans == 0)
for _, reload in ipairs({ false, true }) do
  local state = viewFor(load(1))
  pip.prepare(state)
  if reload then assert(engine.ShoveyLoad(campaign, state.game, 1))
  else pip.observe(state, rules.ShoveyCopy(state.game), state.game) end
  state.game.ground[14], state.game.won = rules.SHOVEY_LEVER, true
  state.guide.seen[5] = nil
  pip.observe(state, state.game, state.game)
  assert(state.guide.seen[5], "exit used stale lessons")
end

-- Lessons looked up ahead, one earlier level at a time, come out the same.
love.timer = { getTime = os.clock }
local lookups = 0
for _, level in ipairs({ 1, 7, 29, 74, 107, 150, 175 }) do
  local pictures = {}
  for part, ahead in ipairs({ false, true }) do
    records["local.guide.seen"] = nil
    local opened = viewFor(load(level))
    opened.progress.unlocked = level
    while ahead and not pip.lookAhead(opened, opened.game, 0) do lookups = lookups + 1 end
    pip.prepare(opened)
    local pending = {}
    for topic = 0, #guide.keys do pending[#pending + 1] = opened.guide.pending[topic] and topic or nil end
    pictures[part] = table.concat(pending, " ") .. " " .. guide.encode(opened.guide.seen) .. " " .. tostring(opened.guide.next)
  end
  assert(pictures[1] == pictures[2], "looking ahead changes the lessons of level " .. level)
end
assert(lookups > 0, "all lessons were looked up at once")

print("Pip: saved topics, replay, proximity, taps, task auto-completion and unrelated/blocked moves passed")
os.exit(0)
