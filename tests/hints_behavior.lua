local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local replay = require("../game/puzzle/level_replay")
local hints = require("../game/guide/hints")
local guide = require("../game/guide/guide")

local private = io.open("levels/secret.json", "rb")
local campaign = fixture.campaign(private and private:read("*a"))
if private then private:close() end

local function load(level)
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, level), "load level " .. level)
  return game
end

local function follow(game, route, first, last)
  for at = first or 1, last or #route do
    replay.action(game, string.sub(route, at, at))
  end
end

local function finish(hint)
  for _ = 1, 1001 do
    if hint.status ~= "thinking" then break end
    hints.step(hint)
  end
  assert(hint.status == "ready", "hint status " .. hint.status .. " for level " .. hint.target.level)
  return hint
end

assert(campaign.count == 175)
for level = 1, campaign.count do
  local game = load(level)
  local save, restored = engine.ShoveySave(campaign, game), {}
  local hint = finish(hints.start(campaign, game))
  assert(not hint.restart and hint.focus and hint.focus >= 0 and guide.keys[hint.topic], "opening advice for level " .. level)
  assert(engine.ShoveyRestore(campaign, restored, save) and hints.same(game, restored), "hint-compatible save for level " .. level)
  assert(hint.preview == string.sub(hint.route, hint.match, hint.match + 11))
  follow(game, hint.preview)
  follow(game, hint.route, hint.match + #hint.preview)
  assert(game.won, "opening advice wins level " .. level)

  local middle, route = load(level), campaign.solutions[level]
  follow(middle, route, 1, math.floor(#route / 2))
  local midway = finish(hints.start(campaign, middle))
  assert(not midway.restart and midway.match, "midpoint advice for level " .. level)
  follow(middle, midway.route, midway.match)
  assert(middle.won, "midpoint advice wins level " .. level)
end

local joined = 0
for level = 1, 20 do
  local base, route = load(level), campaign.solutions[level]
  follow(base, route, 1, math.floor(#route / 2))
  for direction = 0, 3 do
    local detour = rules.ShoveyCopy(base)
    rules.ShoveyMove(detour, direction)
    if detour.player ~= base.player and hints.same(detour, base, true, true) then
      local back = rules.ShoveyCopy(detour)
      rules.ShoveyMove(back, (direction + 2) % 4)
      if hints.same(back, base, true) then
        local hint = finish(hints.start(campaign, detour))
        assert(not hint.restart and not hint.topics and hint.match, "detour advice for level " .. level)
        if hint.route ~= route then joined = joined + 1 end
        follow(detour, hint.route, hint.match)
        assert(detour.won, "the detour rejoins the winning path on level " .. level)
      end
    end
  end
end
assert(joined > 0, "at least one reversible walk needs a new route prefix")

for ticks = 1, 5 do
  local idle = load(1)
  for _ = 1, ticks do rules.ShoveyAnimalsTick(idle) end
  local hint = finish(hints.start(campaign, idle))
  assert(not hint.restart and hint.verifying, "idle fish use a verified route")
  follow(idle, hint.route, hint.match)
  assert(idle.won, "idle fish preserve winning advice")
end

for level = 1001, 1003 do
  local secret = {}
  if level == 1003 or private then
    assert(engine.ShoveyLoad(campaign, secret, level))
    finish(hints.start(campaign, secret))
  else
    assert(not engine.ShoveyLoad(campaign, secret, level), "private rooms remain absent in public builds")
  end
end

local drops = 0
for level = 1, campaign.count do
  local cell = hints.floor(campaign, level)
  if cell then
    drops = drops + 1
    local game, route, reached = load(level), campaign.solutions[level], false
    for at = 1, math.min(#route, 21) do
      replay.action(game, string.sub(route, at, at))
      if game.player == cell then reached = true; break end
    end
    assert(reached and not game.lost and not game.won, "the hint drop is accessible near the start of level " .. level)
  end
end
assert(drops >= 10)

local offRoute = load(1)
rules.ShoveyMove(offRoute, 0)
assert(not finish(hints.start(campaign, offRoute)).restart)
local searchBoard = rules.ShoveyCopy(offRoute)
searchBoard.level = 500
local freeHint = hints.start(campaign, searchBoard)
local search = assert(freeHint.search, "boards without an authored route search from the current state")
finish(freeHint)
assert(not freeHint.restart and freeHint.preview and #freeHint.preview > 0 and search.status == "won")
follow(searchBoard, search.route)
assert(searchBoard.won)
offRoute.lost = true
assert(finish(hints.start(campaign, offRoute)).restart)
offRoute.level = 500
local recovery = hints.start(campaign, offRoute)
assert(recovery.status == "ready" and recovery.restart and guide.keys[recovery.topics[1]] == "shovey_tip_restart")

print("Hints: 175 openings and midpoints, walk detours, idle fish, secret rooms, drops, current-board search and loss recovery passed")
