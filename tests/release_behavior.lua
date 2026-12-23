local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local par = require("../game/puzzle/level_par")
local progress = require("../game/profile/progress")
local replay = require("../game/puzzle/level_replay")
local results = require("../game/profile/level_results")
local shipped = fixture.campaign()
local last = 175
assert(shipped.count == last and levels.ShoveyLevelData(shipped, last + 1) == "" and
  levels.ShoveyLevelSolution(shipped, last + 1) == "")

for _, row in ipairs({
  { 0, 10, 0, 0 }, { -1, 10, 0, 0 }, { 10, 10, 3, 1000 }, { 9, 10, 3, 1000 },
  { 15, 10, 2, 666 }, { 16, 10, 2, 625 }, { 17, 10, 1, 588 }, { 5, 3, 2 }, { 6, 3, 1 }, { 1, 0, 1, 0 },
  { 1, -1, 1, 0 }, { 2147483647, 2147483647, 3, 1000 }, { 11, 10, 3 }, { 12, 10, 2 },
  { 51, 51, 3, 1000 }, { 55, 51, 3, 927 }, { 56, 51, 3 }, { 57, 51, 2 }, { 77, 51, 2 },
  { 78, 51, 2 }, { 85, 51, 2, 600 }, { 86, 51, 1 }, { 2147483647, 2000000000, 3 }, { 2147483647, 1400000000, 2 }, { 2147483647, 1200000000, 1 },
}) do
  local score = results.score(row[1], row[2])
  assert(score.stars == row[3] and (not row[4] or score.score == row[4]))
end
for target = 1, 8 do
  assert(results.score(target, target).stars == 3 and results.score(target + 1, target).stars < 3)
end
assert(results.score(10, 9).stars == 3) -- exactly 900

local game = {}
assert(not engine.ShoveyLoad(shipped, game, last + 1))
assert(par(1, progress.ShoveyBoardMark(shipped, 1)) == 51)
local mismatches = {}
for level = 1, last do
  assert(engine.ShoveyLoad(shipped, game, level))
  local route = levels.ShoveyLevelSolution(shipped, level)
  for at = 1, #route do replay.action(game, string.sub(route, at, at)) end
  local mark = progress.ShoveyBoardMark(shipped, level)
  assert(game.won and not game.lost, "stored solution failed at level " .. level)
  if game.moves ~= par(level, mark) then
    mismatches[#mismatches + 1] = string.format("[%d] = { %.0f, %d }, found %d", level, mark, game.moves, par(level, mark))
  end
  assert(par(level, mark + 1) == 0, "an altered board cannot inherit par")
end
assert(#mismatches == 0, "stale pars\n" .. table.concat(mismatches, "\n"))
local earned = { unlocked = last, completed = {} }
progress.ShoveyRecordWin(shipped, earned, game)
assert(earned.completed[last] and earned.unlocked == last and not progress.ShoveyLevelUnlocked(shipped, earned, last + 1))

local later = last + 5
game.level, earned.unlocked, earned.completed[23] = later, later, true
local saved = progress.ShoveyCampaignSave(shipped, earned, game)
local restored, position = progress.ShoveyCampaignRestore(shipped, saved)
assert(position.level == last and restored.unlocked == later and restored.completed[last] and restored.completed[23])
assert(engine.ShoveyLoad(shipped, position, 23))
position.moves = 3
saved = progress.ShoveyCampaignSave(shipped, restored, position)
restored, position = progress.ShoveyCampaignRestore(shipped, saved)
assert(position.level == 23 and position.moves == 3 and restored.unlocked == later)

print("Release: all 175 winning pars, score boundaries, final level, later progress and active board restore passed")
