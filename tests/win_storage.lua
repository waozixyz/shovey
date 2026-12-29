local fixture = require("./completion_path_fixture")
local progress = require("../game/profile/progress")
local results = require("../game/profile/level_results")
local play = require("../game/play/shovey_view")
local disk = fixture.new()
local level, owner, map = 1, "", fixture.map()
local prefix = "local.path.best.1."
fixture.win(disk, level, map, "22", owner)
fixture.win(disk, level, map, "3131313122", "other")
local original = disk.read(prefix .. "0.meta")
local second = disk.read(prefix .. "1.meta")
local blocked, reads = nil, 0
local function yes() return true end
local function read(name)
  if name:find(prefix, 1, true) then reads = reads + 1 end
  if name == blocked then return nil, false end
  return disk.records[name], disk.records[name] == nil
end
disk.read = read
love = { filesystem = { write = disk.write } }
local host = { read = read, write = disk.write, ready = yes, flush = yes, missing = yes }
local earned = 0
local view = { campaign = disk.campaign, page = "play", mini = true, muted = true,
  progress = progress.ShoveyProgressNew(), rewards = { campaign = 1 }, now = 1, levelResultsHost = host,
  earnedWin = function(_, who) assert(who == owner); earned = earned + 1; return true end }
local function win()
  local path, game = fixture.start(disk, level, map, owner)
  for action in ("3131313122"):gmatch(".") do game = fixture.act(path, game, action) end
  assert(game.won)
  view.game, view.completionPath = game, path
end
win()
for _, name in ipairs({prefix .. "index", prefix .. "0.meta", prefix .. "1.meta"}) do
  blocked = name
  play.save(view)
  assert(disk.records[prefix .. "0.meta"] == original and disk.records[prefix .. "1.meta"] == second,
    "lost an existing route after refused read of " .. name)
  assert(view.saveFailed and view.checkpointPending and earned > 0 and view.progress.completed[1])
  assert(not view.completionPath.submitted and disk.calls == 0)
end
blocked, reads = nil, 0
play.save(view)
assert(not view.saveFailed and not view.checkpointPending and disk.calls == 1)
assert(reads == 3 and disk.records[prefix .. "2.meta"], reads)
assert(results.classicBest(view, owner, level).best_moves == 2)
print("Win retained both profiles through refused reads, kept the unlock and scanned route history once")
-- A proof receipt cannot acknowledge the separate score file or the
-- final checkpoint metadata. A retry must not submit the proof twice.
local key = results.key("shovey.classic", owner, level)
disk.records[key], view.levelResults = nil, nil
local write = host.write
host.write = function(name, value) return name ~= key and write(name, value) end
win()
play.save(view)
assert(view.saveFailed and view.checkpointPending and view.completionPath.submitted and disk.calls == 2,
  "a submitted proof hid the failed score write")
host.write = write
play.save(view)
assert(not view.saveFailed and not view.checkpointPending and disk.calls == 2)
assert(results.classicBest(view, owner, level).best_moves == 2)
win()
local save = disk.write
disk.write = function(name, value)
  if name == "local.path.meta" and view.completionPath.submitted then return false end
  return save(name, value)
end
play.save(view)
assert(view.saveFailed and view.checkpointPending and disk.calls == 3)
disk.write = save
play.save(view)
assert(not view.checkpointPending and disk.calls == 3 and view.completionPath.decode(disk.read("local.path.meta")).submitted)
print("Refused score and final receipt writes kept the checkpoint pending without duplicate submissions")
os.exit(0)
