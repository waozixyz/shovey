-- Matched player actions, before the win writes to disk. No rendering or audio.
local play = require("../../game/play/shovey_view")
local board = require("../../game/play/shovey_board")
local rules = require("../../game/puzzle/rules")
local engine = require("../../game/puzzle/engine")
local fixture = require("../../tests/completion_path_fixture")
local campaign = require("../../tests/test_support").campaign()
local solution = campaign.solutions[1]
assert(#solution == 51)
love = { filesystem = { write = function() return true end } }
local plain = rules.ShoveyPlainWalk
local function full() return false end
local function run(predicate, checkpoints)
  rules.ShoveyPlainWalk = predicate
  local path, game = fixture.start(fixture.new(), 1, campaign.boards[1], "")
  local view = { game = game, campaign = campaign, page = "play", completionPath = path,
    guide = { level = 1, seen = {}, pending = {} }, walls = {}, muted = true, boardLandscape = false }
  view.layers = board.layers(game, 0, false, view.walls)
  local start = os.clock()
  for i = 1, 50 do
    view.now = i / 10
    play.act(view, tonumber(solution:sub(i, i)))
    if checkpoints then
      assert(view.saveDue and not view.slide and path.complete)
      local result = engine.ShoveySave(campaign, view.game) .. path.trace .. path.actions
      if checkpoints[i] then assert(result == checkpoints[i]) else checkpoints[i] = result end
    end
  end
  local elapsed = os.clock() - start
  assert(path.actions == solution:sub(1, 50) and view.game.moves == 50)
  return elapsed * 1000
end
local checkpoints, walks = {}, 0
run(full, checkpoints)
run(function(game, direction)
  local walk = plain(game, direction)
  if walk then walks = walks + 1 end
  return walk
end, checkpoints)
assert(walks > 0)
print("Matched checkpoints", #checkpoints, "snapshots skipped", walks)
for pair = 1, 5 do
  local a, b
  if pair % 2 == 1 then a = run(full); b = run(plain) else b = run(plain); a = run(full) end
  print(string.format("full %.3f walk %.3f ms", a, b))
end
os.exit(0)
