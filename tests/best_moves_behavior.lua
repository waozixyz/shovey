-- Shovey's side of the synced best moves: what a level shows after another
-- device played it.
local results = require("../game/profile/level_results")
local bestMoves = require("../game/profile/best_moves")
local levels = require("../game/puzzle/levels")
local json = require("../game/puzzle/json")
local progress = require("../game/profile/progress")
local fixtures = require("./test_support")
local campaign = fixtures.campaign()
local board1, board2 = progress.ShoveyBoardMark(campaign, 1), progress.ShoveyBoardMark(campaign, 2)
local PACK = "shovey.classic"

local function key(level, board)
  return string.format("%d.%.0f", level, board)
end

local function device(owner)
  local files, missing = {}, false
  local host = { files = files, writes = 0 }
  function host.ready() return true end
  function host.flush() return true end
  function host.missing() return missing end
  function host.read(name) missing = files[name] == nil; return files[name] end
  function host.write(name, text) files[name], host.writes = text, host.writes + 1; return true end
  return { campaign = campaign, levelResultsHost = host, owner = owner,
    progressSession = { record = { game = PACK, completed = "11" } } }
end

local function win(view, level, board, moves)
  assert(results.record(view.levelResultsHost, PACK, view.owner, level, board, moves, true))
  view.levelResults = nil
end

local function best(view, level)
  return results.classicBest(view, view.owner, level)
end

-- The reported fault: level 1 won with three stars, then a fresh install.
local phone, tablet = device("one"), device("one")
win(phone, 1, board1, 51)
assert(best(phone, 1).stars == 3 and best(tablet, 1).stars == 0)
assert(results.take(tablet, "one", results.give(phone, "one")))
assert(best(tablet, 1).best_moves == 51 and best(tablet, 1).stars == 3 and best(tablet, 1).score == 1000)

-- The lower number wins on both sides, whoever played last.
win(tablet, 2, board2, 32)
win(phone, 2, board2, 64)
assert(best(phone, 2).stars < 3)
assert(results.take(phone, "one", results.give(tablet, "one")))
assert(best(phone, 2).best_moves == 32 and best(phone, 2).stars == 3)
assert(not results.take(tablet, "one", { [key(2, board2)] = 64 }), "a worse result changes nothing")
assert(best(tablet, 2).best_moves == 32)

-- Taking the same record again writes nothing: it is looked at after each sync.
local writes = phone.levelResultsHost.writes
assert(not results.take(phone, "one", results.give(tablet, "one")))
assert(phone.levelResultsHost.writes == writes)

-- A result of another map version gives no stars here and is no loss either.
local fresh = device("one")
assert(not results.take(fresh, "one", { [key(1, board1 + 1)] = 5 }))
assert(best(fresh, 1).stars == 0)
win(fresh, 1, board1 + 1, 9)
assert(results.give(fresh, "one")[key(1, board1 + 1)] == 9, "the old map's result still reaches the account")
assert(results.take(fresh, "one", { [key(1, board1)] = 51 }))
assert(best(fresh, 1).stars == 3)

-- Another account on the same device gets nothing.
assert(best(phone, 1).stars == 3 and results.classicBest(phone, "two", 1).stars == 0)
assert(next(results.give(phone, "two")) == nil)

-- Levels this version does not know and damaged entries are left alone.
local careful = device("one")
assert(not results.take(careful, "one", { [key(1003, 7)] = 5, ["x.7"] = 5, ["1"] = 5, [key(1, board1)] = 0 }))
assert(careful.levelResultsHost.writes == 0)

-- Two devices and their account through the service calls the player makes.
local function account(owner)
  local cloud = { owner = owner or "one", best = {}, updated_at = 0, gets = 0, puts = 0, answer = "done" }
  function cloud.service(request)
    local value = json.decode(request)
    if value.operation == "status" then
      return '{"status":"done","game_progress":"account-v1","account":"' .. cloud.owner .. '"}'
    end
    assert(value.kind == "game-best" and (value.game or value.document.game) == PACK)
    if cloud.answer ~= "done" then return '{"status":"' .. cloud.answer .. '"}' end
    if value.operation == "get" then cloud.gets = cloud.gets + 1
    else
      assert(value.operation == "put" and value.schema == "entity.game-best.v1")
      cloud.puts = cloud.puts + 1
      for name, moves in pairs(value.document.best) do
        if not cloud.best[name] or moves < cloud.best[name] then
          cloud.best[name], cloud.updated_at = moves, cloud.updated_at + 1
        end
      end
    end
    local entries = {}
    for name, moves in pairs(cloud.best) do entries[#entries + 1] = string.format('"%s":%d', name, moves) end
    return string.format('{"status":"done","revision":%d,"document":{"game":"%s","best":{%s},"updated_at":%d}}',
      cloud.updated_at, PACK, table.concat(entries, ","), cloud.updated_at)
  end
  return cloud
end

local function signedIn(owner, cloud)
  local view = device(owner)
  view.now, view.achievements = 0, {}
  local session = view.progressSession
  session.owner, session.bound, session.available, session.host = owner, true, true, { service = cloud.service }
  function view.pump(playing)
    view.now, session.revision = view.now + 1, cloud.updated_at
    bestMoves.pump(view, playing)
  end
  return view
end

-- A profile change during a score request cannot authorize a write to
-- the replacement account, or import its scores under the old owner.
for _, phase in ipairs({ "get", "put" }) do
  local remote = account()
  local view = signedIn("one", remote)
  win(view, 1, board1, 51)
  remote.best[key(2, board2)], remote.updated_at = 32, 1
  view.progressSession.host.service = function(request)
    local reply = remote.service(request)
    if json.decode(request).operation == phase then remote.owner = "two" end
    return reply
  end
  view.pump()
  print("Switch during best-move request, uploads and imported stars", phase, remote.puts, best(view, 2).stars)
  assert(remote.puts == (phase == "get" and 0 or 1) and best(view, 2).stars == 0)
  assert(not view.progressSession.available and view.progressSession.poll_at == 0)
  remote.owner, view.progressSession.available = "one", true
  view.progressSession.host.service = remote.service
  view.pump()
  assert(best(view, 2).stars == 3 and remote.puts == 1)
end

-- A storage error must not mark an unchanged account revision as applied.
local function interrupted(kind)
  local remote = account()
  local view = signedIn("one", remote)
  local host = view.levelResultsHost
  local read, write, flush, missing = host.read, host.write, host.flush, host.missing
  if kind == "read" then
    win(view, 1, board1, 51)
    host.read = function() return nil end
    host.missing = function() return false end
  else
    remote.best[key(1, board1)], remote.updated_at = 51, 1
    assert(best(view, 1).stars == 0)
    if kind == "write" then host.write = function() return false end
    else
      local staged = false
      host.write = function(...) staged = true; return write(...) end
      host.flush = function() return not staged end
    end
  end
  view.pump()
  local getsBefore = remote.gets
  host.read, host.write, host.flush, host.missing = read, write, flush, missing
  for i = 1, 60 do
    view.now = 1 + i / 120
    bestMoves.pump(view, false)
  end
  assert(remote.gets == getsBefore, "a failed save cannot poll every frame")
  view.now = view.now + bestMoves.WAIT
  view.pump()
  assert(remote.best[key(1, board1)] == 51 and best(view, 1).stars == 3, "unrecovered " .. kind)
  if kind ~= "read" then assert(view.achievements.dirty) end
end
for _, kind in ipairs({ "read", "write", "flush" }) do interrupted(kind) end
print("Best moves recover refused reads, writes and staged flushes without a revision change")

-- A put can remain pending while a get still returns the old document.
local delayed = account()
local sending = signedIn("one", delayed)
win(sending, 1, board1, 51)
local submissions = 0
sending.progressSession.host.service = function(request)
  if json.decode(request).operation == "put" then
    submissions = submissions + 1
    if submissions <= 2 then return '{"status":"pending"}' end
  end
  return delayed.service(request)
end
for frame = 0, 120 do
  sending.now = frame / 60
  bestMoves.pump(sending, false)
  if frame < 120 then assert(not delayed.best[key(1, board1)]) end
end
assert(submissions == 3 and delayed.gets == 3 and delayed.best[key(1, board1)] == 51)
print("Two seconds of delayed acknowledgement, best-move submissions", submissions)

-- Both devices finish offline. Each has the better result on one board.
-- Reconnecting in either order must restore both sets of stars.
local function reconnect(reverse)
  local shared = account()
  local a, b = signedIn("one", shared), signedIn("one", shared)
  shared.answer = "unavailable"
  win(a, 1, board1, 51)
  win(a, 2, board2, 64)
  win(b, 1, board1, 60)
  win(b, 2, board2, 32)
  a.pump()
  b.pump()
  assert(next(shared.best) == nil and best(a, 2).best_moves == 64 and best(b, 1).best_moves == 60)

  shared.answer = "done"
  a.now, b.now = a.now + bestMoves.WAIT, b.now + bestMoves.WAIT
  if reverse then a, b = b, a end
  a.pump()
  b.pump()
  a.pump()
  for _, view in ipairs({ a, b }) do
    assert(best(view, 1).best_moves == 51 and best(view, 1).stars == 3)
    assert(best(view, 2).best_moves == 32 and best(view, 2).stars == 3)
  end
end
reconnect(false)
reconnect(true)

local cloud = account()
local old, new = signedIn("one", cloud), signedIn("one", cloud)
win(old, 1, board1, 51)
old.pump(true)
assert(cloud.gets == 0, "nothing runs while a board is played")
old.pump()
new.pump()
assert(best(new, 1).stars == 3 and new.achievements.dirty, "a fresh install gets its stars back")

-- Without news no file is read and no call is made.
for _ = 1, 3 do old.pump() new.pump() end
local gets, reads, read = cloud.gets, 0, new.levelResultsHost.read
new.levelResultsHost.read = function(name) reads = reads + 1; return read(name) end
for _ = 1, 5 do old.pump() new.pump() end
assert(cloud.gets == gets and reads == 0 and cloud.puts == 1)

-- An answer that is late or refused loses nothing, and a refusal is not repeated every picture.
-- The win is remembered as the player does it, without reading the other levels again.
new.game = { level = 2, won = true, moves = 32 }
new.completionPath = { level = 2, map = levels.ShoveyLevelData(campaign, 2), owner = "one", map_hash = "m",
  host = { read = function() end }, decode = function() return { count = 0 } end, number = function(value) return value end }
reads = 0
assert(results.rememberClassic(new) and reads == 1)
for _, answer in ipairs({ "pending", "failed", "rejected", "unavailable" }) do
  cloud.answer = answer
  new.pump()
  assert(best(new, 2).best_moves == 32 and not cloud.best[key(2, board2)])
  new.now = new.now + bestMoves.WAIT
end
cloud.answer, reads = "done", 0
new.pump()
assert(reads == 0, "sending a win reads no other level")
old.pump()
assert(cloud.best[key(2, board2)] == 32 and best(old, 2).stars == 3)

-- A guest and another account stay out of it.
gets = cloud.gets
signedIn("", cloud).pump()
assert(cloud.gets == gets)
local other = account("two")
old.progressSession.owner, old.progressSession.host = "two", { service = other.service }
old.owner = "two"
old.pump()
assert(next(other.best) == nil, "one account's results do not reach another")

-- The result of an earlier map is sent before the new map's result replaces it here.
local updated = signedIn("three", account("three"))
win(updated, 1, board1 + 1, 9)
local three = account("three")
three.best[key(1, board1)], three.updated_at = 51, 1
updated.progressSession.host.service = three.service
updated.pump()
assert(three.best[key(1, board1 + 1)] == 9 and best(updated, 1).best_moves == 51)
print("Best moves reach every device and never get worse")

-- The account retains both revisions. The device has only one slot per
-- level, so restoring a campaign must restore the corresponding score too.
local function revisit()
  local remote = account()
  local view = signedIn("one", remote)
  local alternate = { count = 2, boards = { campaign.boards[2], campaign.boards[2] } }
  remote.best[key(1, board1)], remote.best[key(1, board2)] = 51, 32
  remote.best[key(2, board2)], remote.updated_at = 32, 1
  view.pump()
  assert(best(view, 1).stars == 3 and best(view, 2).stars == 3)
  local read, unchanged = view.levelResultsHost.read, 0
  local second = results.key(PACK, "one", 2)
  view.levelResultsHost.read = function(name)
    if name == second then unchanged = unchanged + 1 end
    return read(name)
  end
  view.campaign = alternate
  view.pump()
  assert(best(view, 1).best_moves == 32)
  view.campaign = campaign
  view.pump()
  print("Returning campaign stars, unchanged level reads, uploads", best(view, 1).stars, unchanged, remote.puts)
  assert(best(view, 1).stars == 3 and unchanged == 0 and remote.puts == 0)
  -- Replaying more slowly leaves the better on-disk score in place.
  view.game = { level = 1, won = true, moves = 80 }
  view.completionPath = { level = 1, map = campaign.boards[1], owner = "one" }
  local gets = remote.gets
  assert(results.rememberClassic(view, 80))
  view.pump()
  assert(remote.gets == gets and best(view, 1).best_moves == 51)
end
revisit()

-- A transient local read error must not hide guest stars forever. The map
-- and achievements can visit the same level many times before it recovers.
local function guestStars()
  assert(require("../game/i18n/locales").select("en"))
  local identity = require("../game/profile/account")
  local awards = require("../game/profile/achievements")
  local storage = require("../game/shop/storage")
  local codec = require("../game/editor/codec")
  local encode, snapshots = codec.encode, 0
  codec.encode = function(value)
    if value.achievements then snapshots = snapshots + 1 end
    return encode(value)
  end
  local guest = device("")
  local host = guest.levelResultsHost
  host.service = function() return '{"status":"done","game_progress":"account-v1","account":"local"}' end
  identity.install({ records = host.service })
  identity.pump()
  storage.read = function() return nil, true end
  guest.now, guest.achievements, guest.rewards = 0, awards.new(host), { owner = "", chest = 0 }
  guest.progressSession.bound, guest.progressSession.owner = true, ""
  win(guest, 1, board1, 51)
  local read, missing, refused, attempts, absent = host.read, host.missing, true, 0, 0
  local key1, key2 = results.key(PACK, "", 1), results.key(PACK, "", 2)
  function host.read(name)
    if name == key1 then
      attempts = attempts + 1
      if guest.now < 2 then refused = true; return nil end
    elseif name == key2 then absent = absent + 1 end
    refused = false
    return read(name)
  end
  function host.missing() return not refused and missing() end
  for frame = 0, 119 do
    guest.now = frame / 60
    awards.pump(guest, false)
    assert(best(guest, 1).stars == 0 and best(guest, 2).stars == 0)
  end
  assert(not guest.achievements.rows[5].awarded)
  print("Profile achievement encodings before opening the profile", snapshots)
  assert(snapshots == 0)
  local shown = awards.snapshot(guest.achievements)
  assert(shown == encode({owner = "", achievements = guest.achievements.rows}))
  assert(awards.snapshot(guest.achievements) == shown and snapshots == 1)
  guest.now = 2
  awards.pump(guest, false)
  print("Guest score reads after two seconds, refused then recovered / missing", attempts, absent)
  assert(guest.achievements.rows[5].awarded and best(guest, 1).stars == 3, "guest stars stayed hidden")
  assert(attempts == 3 and absent == 1)
  assert(snapshots == 1 and json.decode(awards.snapshot(guest.achievements)).achievements[5].awarded)
  local owner = identity.owner
  identity.owner = function() return string.rep("c", 64) end
  assert(awards.snapshot(guest.achievements) == "" and snapshots == 2)
  identity.owner = owner
  codec.encode = encode
  local books = require("../game/shop/collectibles")
  local probes = 0
  storage.read = function(name)
    assert(name == "collectibles.v1.guest")
    probes = probes + 1
    if guest.now < 4 then return nil, false end
    return string.rep("1", 16) .. string.rep("0", 48)
  end
  assert(not books.read())
  probes, guest.achievements.dirty = 0, true
  for frame = 0, 119 do
    guest.now = 2 + frame / 60
    awards.pump(guest, false)
  end
  assert(not guest.achievements.rows[7].awarded)
  guest.now, guest.rewards.chest = 4, 1
  local writes = host.writes
  awards.pump(guest, false)
  print("Writes for two collection awards and a chest", host.writes - writes)
  assert(host.writes == writes + 1 and guest.achievements.rows[9].awarded)
  local shared = require("../game/profile/shared_progress")
  local reopened = shared.new("shovey.achievements", host)
  assert(shared.openLocal(reopened, "") and reopened.record.completed == "100010111")
  guest.achievements.dirty = true
  awards.pump(guest, false)
  assert(host.writes == writes + 1, "recount rewrote unchanged awards")
  print("Guest book probes during refusal and recovery", probes)
  assert(guest.achievements.rows[7].awarded and guest.achievements.rows[8].awarded, "collection awards stayed hidden")
  assert(probes == 3)
  -- Reconstruct a guest with the same completed boards and no award file.
  -- A refused batch must survive a recount and flush before restart.
  local awardKey = shared.name("", "shovey.achievements")
  host.files[awardKey] = nil
  guest.achievements = awards.new(host)
  local retry = guest.achievements.session
  assert(shared.openLocal(retry, "", true))
  local write, attempts = host.write, 0
  host.write = function(name) assert(name == awardKey); attempts = attempts + 1; return false end
  for i = 0, 59 do
    guest.now = 5 + i / 60
    awards.pump(guest, false)
  end
  assert(not retry.durable and retry.dirty and retry.record.completed == "100010111")
  assert(attempts <= 5 and not host.files[awardKey])
  host.write, guest.now = write, 7
  awards.pump(guest, false)
  reopened = shared.new("shovey.achievements", host)
  assert(retry.durable and shared.openLocal(reopened, "") and reopened.record.completed == "100010111")
  print("Batched guest awards survived refused storage and restart", attempts)
end
guestStars()

-- A refused score must not keep refreshing another level's stars and
-- achievements while recovery waits for writable storage.
local function partialRecovery()
  local view = device("")
  local host = view.levelResultsHost
  local journal = require("../game/profile/shared_progress").name("", "shovey.scores")
  host.files[journal] = string.format('{"%s":51,"%s":32}', key(1, board1), key(2, board2))
  local one, two = results.key(PACK, "", 1), results.key(PACK, "", 2)
  local read, write, reads = host.read, host.write, 0
  function host.read(name)
    if name == one then reads = reads + 1 end
    return read(name)
  end
  function host.write(name, value)
    return name ~= two and write(name, value)
  end
  view.achievements = {}
  for frame = 0, 119 do
    view.now = frame / 60
    assert(not results.retry(view, ""))
    if frame == 0 then assert(view.achievements.dirty); view.achievements.dirty = false end
  end
  print("Recovered level reads while another score is refused", reads)
  assert(reads == 1 and not view.achievements.dirty)
  host.write, view.now = write, 2
  assert(results.retry(view, "") and view.achievements.dirty and host.files[journal] == "{}")
  assert(best(view, 1).best_moves == 51 and best(view, 2).best_moves == 32)
end
partialRecovery()

-- An offline win may outlive a downloaded map. Let the guest handoff finish
-- without applying that score to a different puzzle at the same level.
local function offlineRevision()
  local shared = require("../game/profile/shared_progress")
  local guest = device("")
  local host = guest.levelResultsHost
  local source, destination = shared.name("", "shovey.scores"), shared.name("one", "shovey.scores")
  local write = host.write
  guest.game = { level = 1, won = true, moves = 51 }
  guest.completionPath = { level = 1, map = campaign.boards[1], owner = "" }
  host.write = function(name, value) return name == source and write(name, value) end
  assert(not results.rememberClassic(guest, 51) and host.files[source])
  guest.campaign = { count = 1, boards = { campaign.boards[2] } }
  host.write = write
  assert(results.retry(guest, ""))
  print("Pending guest moves after a campaign change", json.decode(host.files[source])[key(1, board1)])
  assert(json.decode(host.files[source])[key(1, board1)] == 51 and best(guest, 1).stars == 0)
  host.write = function(name, value) return name ~= destination and write(name, value) end
  assert(not results.join(guest, "", "one") and not host.files[destination])
  host.write = write
  assert(results.join(guest, "", "one"))
  local writes = host.writes
  assert(results.join(guest, "", "one") and host.writes == writes)
  local remote = account()
  local reopened = signedIn("one", remote)
  reopened.levelResultsHost, reopened.campaign = host, guest.campaign
  assert(results.retry(reopened, "one") and best(reopened, 1).stars == 0)
  reopened.pump()
  local read, reads = host.read, 0
  host.read = function(name) reads = reads + 1; return read(name) end
  for frame = 1, 120 do assert(results.retry(reopened, "one")) end
  local idle = reads
  local second = signedIn("one", remote)
  second.pump()
  print("Second device stars before first board returns", best(second, 1).stars)
  assert(idle == 0 and remote.puts == 1 and best(second, 1).stars == 3)
  assert(best(reopened, 1).stars == 0 and not remote.best[key(1, board2)])
  reopened.campaign = campaign
  assert(results.retry(reopened, "one") and best(reopened, 1).stars == 3)
  reopened.pump()
  assert(remote.puts == 1 and remote.best[key(1, board1)] == 51 and host.files[destination] == "{}")
  assert(results.retry(reopened, "two") and results.classicBest(reopened, "two", 1).stars == 0)
  print("Guest revision recovered after handoff and restart, idle reads and uploads", idle, remote.puts)
end
offlineRevision()

-- A previously saved guest result needs the same protection if the current
-- campaign has replaced one level and temporarily omitted another.
local function savedRevision()
  local guest = device("")
  local host = guest.levelResultsHost
  win(guest, 1, board1, 51)
  win(guest, 2, board2, 40)
  guest.progressSession.record.completed = "111"
  win(guest, 3, progress.ShoveyBoardMark(campaign, 3), 47)
  guest.campaign = { count = 1, boards = { campaign.boards[2] } }
  local destination = require("../game/profile/shared_progress").name("one", "shovey.scores")
  host.files[destination] = string.format('{"%s":32}', key(2, board2))
  local writes = host.writes
  assert(results.join(guest, "", "one"))
  assert(results.join(guest, "", "one"))
  print("Journal writes across two handoffs for changed and missing boards", host.writes - writes)
  assert(host.writes - writes == 1)
  local reopened = device("one")
  reopened.levelResultsHost = host
  assert(results.retry(reopened, "one"))
  assert(best(reopened, 1).best_moves == 51 and best(reopened, 2).best_moves == 32)
  assert(best(reopened, 3).best_moves == 47)
end
savedRevision()

-- A journal can become readable after the normal score sync has settled.
-- Publish only completed levels of the bound owner, once per improvement.
local function lateJournal()
  local shared = require("../game/profile/shared_progress")
  local remote = account()
  local view = signedIn("one", remote)
  local host = view.levelResultsHost
  view.campaign = { count = 1, boards = { campaign.boards[2] } }
  view.progressSession.record.completed = "1"
  host.files[shared.name("two", "shovey.scores")] = string.format('{"%s":1}', key(1, board1))
  host.files[shared.name("one", "shovey.scores")] = string.format(
    '{"%s":51,"%s":32,"01.7":5,"1.4294967296":3}', key(1, board1), key(2, board2))
  assert(results.retry(view, "two"))
  view.pump()
  assert(remote.puts == 0)
  assert(results.retry(view, "one"))
  view.pump()
  assert(remote.puts == 1 and remote.best[key(1, board1)] == 51 and not remote.best[key(2, board2)])
  assert(not remote.best["01.7"] and not remote.best["1.4294967296"])
  view.pump()
  view.progressSession.record.completed = "11"
  view.pump()
  assert(remote.puts == 2 and remote.best[key(2, board2)] == 32)
  view.pump()
  local gets = remote.gets
  for frame = 1, 120 do view.pump() end
  print("Deferred scores, settled reads and total uploads", remote.gets - gets, remote.puts)
  assert(remote.gets == gets and remote.puts == 2 and best(view, 1).stars == 0)
end
lateJournal()

-- A completion bit can arrive after the first best-move sync. Discover the
-- locally saved score even when the account revision hasn't changed again.
local function lateCompletion()
  local remote = account()
  local view = signedIn("one", remote)
  win(view, 1, board1, 51)
  win(view, 2, board2, 32)
  view.progressSession.record.completed = "10"
  view.pump()
  view.pump()
  assert(remote.puts == 1 and not remote.best[key(2, board2)])
  local host, first, second = view.levelResultsHost, 0, 0
  local one, two = results.key(PACK, "one", 1), results.key(PACK, "one", 2)
  local read, missing, refused = host.read, host.missing, true
  host.read = function(name)
    if name == one then first = first + 1 end
    if name == two then second = second + 1; if refused then return nil end end
    return read(name)
  end
  host.missing = function() return not refused and missing() end
  view.progressSession.record.completed = "11"
  view.pump()
  for frame = 1, 120 do bestMoves.pump(view, false) end
  print("Late completion, old and refused score reads", first, second)
  assert(first == 0 and second == 1 and remote.puts == 1)
  refused, view.now = false, view.now + bestMoves.WAIT
  view.pump()
  view.pump()
  assert(first == 0 and second == 2 and remote.puts == 2 and remote.best[key(2, board2)] == 32)
end
lateCompletion()
