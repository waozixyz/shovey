local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local replay = require("../game/puzzle/level_replay")
local levels = require("../game/puzzle/levels")
local results = require("../game/profile/level_results")
local completion = require("../game/play/completion_path")
local play = require("../game/play/shovey_view")
local private = io.open("levels/secret.json", "rb")
local campaign = fixture.campaign(private and private:read("*a"))
if private then private:close() end

local function load(level)
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, level))
  return game
end

local function forbidden()
  error("secret results accessed storage or drawing")
end

love = { filesystem = setmetatable({}, { __index = forbidden }), graphics = setmetatable({}, { __index = forbidden }) }
assert(#levels.ShoveyLevelData(campaign, levels.CHEST_LEVEL) > 0)
local cache = { owner = "", campaign = campaign, [1] = { best_moves = 51, score = 1000, stars = 3 } }
local view = { campaign = campaign, levelResults = cache,
  levelResultsHost = setmetatable({}, { __index = forbidden }) }

for level = levels.SHOVEY_SECRET_UP, levels.CHEST_LEVEL do
  if #levels.ShoveyLevelData(campaign, level) > 0 then
    local parent, game = load(29), load(level)
    parent.moves, parent.keys = 17, 2
    local checkpoint = engine.ShoveySave(campaign, parent)
    local solution = levels.ShoveyLevelSolution(campaign, level)
    for at = 1, #solution do
      assert(replay.action(game, string.sub(solution, at, at)))
    end
    assert(game.won and not game.lost)

    local legacy = { best_moves = 1, score = 1000, stars = 3 }
    cache[level] = legacy
    view.game, view.secretParent, view.saveFailed = game, parent, true
    local best = results.classicBest(view, "", level)
    assert(best.best_moves == 0 and best.stars == 0 and best.score == 0)
    assert(results.rememberClassic(view))
    play.save(view)
    assert(view.saveFailed and cache[level] == legacy, "the old cache and any unrelated failure survive")

    view.now = 10
    play.updateSecretWin(view)
    assert(view.game.level == level and view.secretWonAt == 10 and not play.resultVisible(view, false))
    view.now = 10.74
    play.updateSecretWin(view)
    assert(view.game.level == level and not play.resultVisible(view, false))
    view.now = 10.75
    play.updateSecretWin(view)
    assert(not view.secretParent and not view.secretWonAt and view.enteredAt == view.now and not play.resultVisible(view, false))
    assert(view.game == parent and engine.ShoveySave(campaign, view.game) == checkpoint, "exact parent checkpoint")
  end
end

local best = results.classicBest(view, "", 1)
assert(best.best_moves == 51 and best.stars == 3 and best.score == 1000)
view.game = load(1)
view.game.won, view.now, view.enteredAt = true, 20, nil
play.updateLevelChange(view)
assert(view.wonAt == 20 and not play.resultVisible(view, false))
view.now = 20.749
assert(not play.resultVisible(view, false))
view.now = 20.75
assert(not play.resultVisible(view, true) and play.resultVisible(view, false))
view.game.won, view.finaleDismissed = true, true
assert(not play.resultVisible(view, false) and view.finaleDismissed)
view.game.won = false
assert(not play.resultVisible(view, false) and not view.finaleDismissed)

local store = {}
-- Move counts remain evidence; the visible rating follows one score scale.
for _, target in ipairs({ 16, 51, 270 }) do
  local previous = 1001
  for moves = 1, target * 3 do
    local rating = results.score(moves, target)
    assert(rating.best_moves == moves and rating.score <= previous)
    assert(rating.stars == (rating.score >= 900 and 3 or rating.score >= 600 and 2 or 1))
    previous = rating.score
  end
  assert(results.score(target, target).score == 1000 and results.score(target, target).stars == 3)
end
assert(results.score(10, 9).score == 900 and results.score(10, 9).stars == 3)
assert(results.score(15, 9).score == 600 and results.score(15, 9).stars == 2)
assert(results.score(16, 9).stars == 1)
assert(results.score(0, 51).stars == 0)

local host = {
  read = function(key) return store[key] end,
  write = function(key, text) store[key] = text; return true end,
  ready = function() return true end,
  flush = function() return true end,
  missing = function() return true end,
}
local path = completion.new(host)
host.checkpoint = function(game) return engine.ShoveySave(campaign, game) end
path:start(view.game, levels.ShoveyLevelData(campaign, 1), "")
view.completionPath, view.levelResultsHost = path, host
view.game.won, view.game.moves = true, 51
assert(path:keepBest(view.game))
view.game.moves = 120
assert(results.rememberClassic(view))
assert(results.classicBest(view, "", 1).best_moves == 51, "the saved shorter route determines the best result")
local score, calculations = results.score, 0
results.score = function(moves, target)
  calculations = calculations + 1
  return score(moves, target)
end
for frame = 1, 75 do assert(results.classicScore(view).score == 425) end
print("Classic calculations across 75 result frames", calculations)
assert(calculations == 1)
view.game.moves = 51
assert(results.classicScore(view).score == 1000 and calculations == 2)
view.game.moves = 120
assert(results.classicScore(view).score == 425)
path.map = levels.ShoveyLevelData(campaign, 2)
assert(results.classicScore(view).score == 0 and results.rememberClassic(view), "an updated board cannot score the previous board")

path.map = levels.ShoveyLevelData(campaign, 1)
assert(results.classicScore(view).score == 425)
results.score = score
print("Secret results: real wins, untouched legacy cache, no score/storage, timed exact parent return and Classic scoring passed")
os.exit(0)
