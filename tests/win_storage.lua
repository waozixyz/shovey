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
local function writeResult(name, text)
  if name:match("^earned%.shovey%.scores%.") then disk.records[name] = text; return true end
  return disk.write(name, text)
end
local host = { read = read, write = writeResult, ready = yes, flush = yes, missing = yes }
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
assert(results.retry(view, owner))
disk.records[key], view.levelResults = nil, nil
host.write = function(name, value) return name ~= key and write(name, value) end
win()
play.save(view)
disk.records["local.path.meta"] = nil
local restarted = { campaign = view.campaign, levelResultsHost = host, now = 0, achievements = {} }
assert(results.retry(restarted, "other") and not disk.records[key])
assert(not results.retry(restarted, owner))
host.write = write
assert(not results.retry(restarted, owner))
restarted.now = 1
assert(results.retry(restarted, owner) and restarted.achievements.dirty)
assert(results.classicBest(restarted, owner, level).best_moves == 2 and disk.calls == 4)
assert(results.retry({ campaign = view.campaign, levelResultsHost = host }, owner))
print("Refused score survived checkpoint replacement and restart, isolated by owner")
-- The player checks pending rewards on every update. A refused local
-- write should not hammer the disk, and an explicit retry must work now.
local store = require("./shop_storage_fixture").new()
local coins = require("../game/shop/completion_coins")
local items = require("../game/shop/collectibles")
local _, board = fixture.start(disk, 3, map, "")
board.won = true
local waiting = { campaign = disk.campaign, game = board, muted = true, now = 0,
  progress = { unlocked = 3, completed = {} }, rewards = { campaign = 1 },
  pendingCollectible = { index = 1, owner = "" } }
local failedCoins, failedItems = 0, 0
local persist = love.filesystem.write
love.filesystem.write = function(name, value)
  if name == "completion.coins.v1.guest" then failedCoins = failedCoins + 1; return false end
  if name == "collectibles.v1.guest" then failedItems = failedItems + 1; return false end
  return persist(name, value)
end
play.save(waiting)
for frame = 0, 119 do
  waiting.now = frame / 60
  play.retryRewards(waiting, waiting.now)
end
print("Refused coin and collectible writes in two seconds", failedCoins, failedItems)
assert(failedCoins == 8 and failedItems == 8 and waiting.pendingCompletionCoin and waiting.pendingCollectible)
love.filesystem.write = persist
play.retryRewards(waiting)
assert(not waiting.pendingCompletionCoin and not waiting.pendingCollectible)
assert(coins.total("") == 15 and items.found(1, "") and waiting.progress.completed[3])

-- Local progress, best, score and queued route share one durability barrier.
-- Use independent staged and durable files so reopening really drops writes.
local shared = require("../game/profile/shared_progress")
local records = require("../game/profile/local_records")
local storage = require("../game/shop/storage")
local pending = require("../game/profile/pending_wins")
local function grouped(who)
  local session = shared.new("shovey.classic", records.host())
  assert(shared.openLocal(session, who))
  local localHost, queue = fixture.new(), {}
  localHost.read, localHost.write, localHost.flush = storage.read, love.filesystem.write, love.filesystem.flush
  localHost.status = "pending"
  localHost.defer = function(account, request) return pending.add(queue, account, request) end
  local route, state = fixture.start(localHost, 1, map, who)
  for i = 1, 2 do state = fixture.act(route, state, "2") end
  assert(state.won)
  return { game = state, campaign = localHost.campaign, progress = progress.ShoveyProgressNew(),
    rewards = { campaign = 1 }, now = 1, levelResultsHost = records.host(), completionPath = route,
    progressSession = session, bestMoves = { owner = who, own = {} },
    earnedWin = function(v, id, group)
      assert(id == session.owner)
      return shared.save(session, v.game.level, true, true, group)
    end }
end
local function verifyWin(v, who)
  local suffix = who == "" and "guest" or who
  local index = "earned.shovey.wins." .. suffix .. ".v1"
  local proof = v.completionPath.decode(store.durable[index .. ".1"])
  assert(store.durable[index] == "1 1" and proof.expected_owner == who and proof.actions == "22")
  assert(v.completionPath.decode(store.durable[shared.name(who, "shovey.classic")]).earned.completed == "1")
  assert(v.completionPath.decode(store.durable[results.key("shovey.classic", who, 1)]).moves == 2)
  assert(store.durable["local.campaign"] and store.durable[prefix .. "index"])
  assert(v.progressSession.durable and not v.checkpointPending and next(v.bestMoves.own))
end
local player = grouped("")
local before = store.flushes
play.save(player)
assert(store.flushes == before + 1 and player.completionPath.host.calls == 0)
store:reload()
verifyWin(player, "")
-- The durable checkpoint may predate the queue acknowledgement. A duplicate
-- route must still flush the repaired score without adding a second entry.
store.staged[key], store.durable[key] = nil, nil
local resumed = grouped("")
assert(resumed.completionPath:restore(resumed.game) and not resumed.completionPath.submitted)
before = store.flushes
play.save(resumed)
assert(store.flushes == before + 1)
store:reload()
verifyWin(resumed, "")
local retry = grouped(store.a)
store.flushable = false
play.save(retry)
assert(retry.checkpointPending and not retry.progressSession.durable and not retry.completionPath.submitted)
assert(not next(retry.bestMoves.own) and not store.durable[results.key("shovey.classic", store.a, 1)])
store.flushable = true
play.save(retry)
store:reload()
verifyWin(retry, store.a)
verifyWin(resumed, "")
local blockedBest = grouped(store.b)
local previousRead = blockedBest.completionPath.host.read
blockedBest.completionPath.host.read = function(name)
  if name == prefix .. "index" then return nil, false end
  return previousRead(name)
end
play.save(blockedBest)
assert(blockedBest.checkpointPending and blockedBest.progressSession.durable and not blockedBest.completionPath.submitted)
store:reload()
assert(blockedBest.completionPath.decode(store.durable[shared.name(store.b, "shovey.classic")]).earned.completed == "1")
print("One flush per win, immediate restart, duplicate queue, refused flush and blocked best preserved both profiles")

-- A browser saves a win over three frames. It leaves the same records, and
-- another result can be shown only when all of it is stored.
local function savedWin(web)
  local copy = fixture.new()
  love.filesystem.write = copy.write
  local localHost = { read = function(name) return copy.records[name], copy.records[name] == nil end,
    write = function(name, text) copy.records[name] = text; return true end, ready = yes, flush = yes, missing = yes }
  local path, game = fixture.start(copy, 1, map, "")
  for _ = 1, 2 do game = fixture.act(path, game, "2") end
  assert(game.won)
  local wins = 0
  local saved = { campaign = copy.campaign, page = "play", muted = true, progress = progress.ShoveyProgressNew(),
    rewards = { campaign = 1 }, now = 1, web = web, levelResultsHost = localHost, game = game, completionPath = path,
    earnedWin = function() wins = wins + 1; return true end }
  local frames = 0
  if web then
    saved.saveDue, saved.checkpointPending = true, true
    while saved.saveDue or saved.proofDue do
      assert(saved.checkpointPending and wins == 0, "the win was announced before it was stored")
      play.saveStep(saved, true)
      frames = frames + 1
    end
  else play.save(saved) end
  assert(wins == 1 and copy.calls == 1 and path.submitted and not saved.saveFailed and not saved.checkpointPending)
  return copy.records, frames
end
local once, parted, frames = savedWin(false), savedWin(true)
assert(frames == 3)
for name, value in pairs(once) do assert(parted[name] == value, name) end
for name in pairs(parted) do assert(once[name], name) end
print("A win saved over three frames leaves the same records")
os.exit(0)
