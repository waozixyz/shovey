local fixture = require("./completion_path_fixture")
local paths = require("../game/play/completion_path")
local store = require("./shop_storage_fixture").new()
local host = fixture.new()
local first, other = store.a, store.b
host.status = "pending"
local path, game = fixture.win(host, 1, fixture.map(), "22", first)
assert(path:submit(game) == 1 and not path.submitted, "pending is not a durable receipt")
assert(path:save(game))
local restored = paths.new(host)
assert(restored:restore(game) and not restored.submitted)
local pending = require("../game/profile/pending_wins")
local state = {}
host.defer = function(owner, request) return pending.add(state, owner, request) end
store.writable = false
assert(restored:retry(game, other, 0) == nil and host.calls == 1)
assert(restored:retry(game, first, 0) == false and not restored.submitted)
store.writable = true
assert(restored:retry(game, first, 0.5) == nil)
assert(restored:retry(game, first, 1) and store.flushes == 1)
local nextPath, nextGame = fixture.win(host, 2, fixture.map(), "22", first)
nextPath.actions = string.rep("2", paths.ACTIONS)
assert(nextPath:submit(nextGame) == 1 and nextPath.submitted and nextPath:save(nextGame))
store:reload()
state = {}
local calls = host.calls
for _, owner in ipairs({other, ""}) do pending.pump(state, owner, 2, host.submit) end
assert(host.calls == calls)
host.status = "unavailable"
pending.pump(state, first, 2, host.submit)
assert(host.calls == calls + 1 and host.submitted.level == 1)
host.status = "pending"
pending.pump(state, first, 2.5, host.submit)
assert(host.calls == calls + 1)
pending.pump(state, first, 3, host.submit)
assert(host.calls == calls + 2 and host.submitted.expected_owner == first)
host.status = "done"
pending.pump(state, first, 4, host.submit)
pending.pump(state, first, 4, host.submit)
assert(host.calls == calls + 4 and host.submitted.level == 2 and host.submitted.actions == nextPath.actions)
for name in pairs(store.durable) do assert(name == "language", name) end
local read = love.filesystem.read
love.filesystem.read = function() error("idle read") end
for i = 1, 100 do pending.pump(state, first, 4 + i, host.submit) end
love.filesystem.read = read
local guest, win = fixture.win(host, 3, fixture.map(), "22", "")
host.status, store.flushable = "pending", false
assert(guest:submit(win) == 1 and not guest.submitted)
store:reload()
store.flushable = true
assert(guest:retry(win, "", 105))
store:reload()
state, calls, host.status = {}, host.calls, "done"
pending.pump(state, first, 106, host.submit)
assert(host.calls == calls)
pending.pump(state, "", 107, host.submit)
assert(host.calls == calls + 1 and host.submitted.expected_owner == "")
local again, level = fixture.win(host, 4, fixture.map(), "22", first)
host.status, store.flushable = "pending", false
assert(again:submit(level) == 1 and not again.submitted)
local writes = store.writes
store.flushable = true
assert(again:retry(level, first, 110) and store.writes == writes)
store:reload()
state, calls, host.status = {}, host.calls, "done"
pending.pump(state, first, 111, host.submit)
pending.pump(state, first, 112, host.submit)
assert(host.calls == calls + 1 and host.submitted.level == 4)
-- A refused local read and a separate pending receipt must not strand the
-- intervening win. Restart before either stalled route recovers.
state, host.status = {}, "pending"
for number = 5, 7 do
  local route, board = fixture.win(host, number, fixture.map(), "22", first)
  if number == 6 then route.actions = string.rep("2", paths.ACTIONS) end
  assert(route:submit(board) == 1 and route.submitted)
end
local key = "earned.shovey.wins." .. first .. ".v1"
local original = store.durable[key .. ".1"]
local storageRead = love.filesystem.read
love.filesystem.read = function(name)
  if name ~= key .. ".1" then return storageRead(name) end
end
local sent = {}
local function deliver(request)
  local proof = paths.decode(request)
  assert(proof.expected_owner == first)
  sent[proof.level] = (sent[proof.level] or 0) + 1
  if proof.level == 6 then assert(#proof.actions == paths.ACTIONS) end
  if proof.level == 7 and host.status == "pending" then return '{"status":"pending"}' end
  return '{"status":"done"}'
end
for t = 120, 125 do pending.pump(state, first, t, deliver) end
assert(sent[6] == 1 and sent[7] and not sent[5], "blocked head stranded a later proof")
assert(store.durable[key .. ".1"] == original and store.durable[key .. ".3"])
love.filesystem.read = storageRead
store:reload()
state, host.status = {}, "done"
local attempts = sent[7]
pending.pump(state, other, 126, deliver)
for t = 127, 133 do pending.pump(state, first, t, deliver) end
assert(sent[5] == 1 and sent[6] == 1 and sent[7] == attempts + 1)
for name in pairs(store.durable) do assert(name == "language", name) end
-- Repeated provider delays should not rebuild a long proof. A failed index
-- removal after a durable receipt should retry cleanup alone.
state, host.status = {}, "pending"
assert(pending.add(state, first, original))
local route, board = fixture.win(host, 8, fixture.map(), "22", first)
route.actions = string.rep("2", paths.ACTIONS)
host.status = "done"
pending.pump(state, first, 134, host.submit)
host.status = "pending"
assert(route:submit(board) == 1 and route.submitted)
local reads, remove = 0, love.filesystem.remove
love.filesystem.read = function(name)
  if name:sub(1, #key + 2) == key .. ".1" then reads = reads + 1 end
  return storageRead(name)
end
pending.pump(state, first, 135, host.submit)
local initial = reads
assert(initial > 1 and host.submitted.level == 8)
for t = 136, 139 do pending.pump(state, first, t, host.submit) end
print("Long proof reads on first attempt and four retries", initial, reads - initial)
local retries = reads - initial
pending.pump(state, nil, 140, host.submit)
pending.pump(state, first, 141, host.submit)
assert(reads == initial * 2 + retries)
host.status, calls = "done", host.calls
love.filesystem.remove = function(name) if name ~= key then return remove(name) end end
pending.pump(state, first, 142, host.submit)
assert(store.durable[key])
love.filesystem.remove = remove
pending.pump(state, first, 143, host.submit)
love.filesystem.read = storageRead
print("Submissions through refused cleanup", host.calls - calls)
assert(host.calls == calls + 1 and retries == 0 and not store.durable[key])
print("Later proofs pass a blocked head, survive restart and drain once")
print("Pending wins survive Next and restart, respect owner and idle without reads")
-- A blocked head can leave both later receipts waiting for local cleanup.
-- Neither a refused marker nor a refused tail trim should resend the win.
state, host.status = {}, "pending"
for number = 9, 11 do
  local route, board = fixture.win(host, number, fixture.map(), "22", first)
  if number == 10 then route.actions = string.rep("2", paths.ACTIONS) end
  assert(route:submit(board) == 1 and route.submitted)
end
local attemptsByLevel, laterReads = {}, 0
local function acknowledge(request)
  local proof = paths.decode(request)
  assert(proof.expected_owner == first)
  attemptsByLevel[proof.level] = (attemptsByLevel[proof.level] or 0) + 1
  if proof.level == 9 and host.status == "pending" then return '{"status":"pending"}' end
  return '{"status":"done"}'
end
store.writable = false
for t = 150, 152 do pending.pump(state, first, t, acknowledge) end
assert(store.durable[key] == "1 3" and attemptsByLevel[10] == 1 and attemptsByLevel[11] == 1)
love.filesystem.read = function(name)
  if name == key .. ".2" or name == key .. ".3" or name:find(".body.", 1, true) then laterReads = laterReads + 1 end
  return storageRead(name)
end
for t = 153, 158 do pending.pump(state, first, t, acknowledge) end
store.writable = true
for t = 159, 164 do pending.pump(state, first, t, acknowledge) end
love.filesystem.read = storageRead
print("Later submissions and extra proof reads through refused cleanup", attemptsByLevel[10], attemptsByLevel[11], laterReads)
assert(attemptsByLevel[10] == 1 and attemptsByLevel[11] == 1 and laterReads == 0)
assert(store.durable[key] == "1 1" and not store.durable[key .. ".2.body.0"])
-- A later win reuses a trimmed slot while the original head is still blocked.
local fresh, nextBoard = fixture.win(host, 12, fixture.map(), "22", first)
assert(fresh:submit(nextBoard) == 1 and fresh.submitted)
host.status = "done"
local beforeCleanup = store.flushes
for t = 165, 170 do pending.pump(state, first, t, acknowledge) end
print("Flushes to remove two accepted wins", store.flushes - beforeCleanup)
assert(store.flushes == beforeCleanup + 2)
assert(attemptsByLevel[12] == 1 and not store.durable[key])
for name in pairs(store.durable) do assert(name == "language", name) end
-- If flushing the final index fails, its next read may finish that flush.
-- The proof and all its chunks must leave storage along with the index.
state, host.status = {}, "pending"
local large, finalBoard = fixture.win(host, 13, fixture.map(), "22", first)
large.actions = string.rep("2", paths.ACTIONS)
assert(large:submit(finalBoard) == 1 and large.submitted)
assert(store.durable[key .. ".1.body.1"])
store.flushable, host.status = false, "done"
pending.pump(state, first, 171, acknowledge)
assert(store.durable[key] and store.durable[key .. ".1.body.1"])
store.flushable = true
pending.pump(state, first, 172, acknowledge)
store:reload()
print("Submissions and retained chunks after delayed cleanup flush", attemptsByLevel[13], store.durable[key .. ".1.body.1"] and 1 or 0)
assert(attemptsByLevel[13] == 1 and not store.durable[key])
for name in pairs(store.durable) do assert(name == "language", name) end
-- A single refused chunk removal can outlive the session. Keep the slot
-- reachable until the remaining chunk can be discarded, even after restart.
state, host.status = {}, "pending"
local interrupted, interruptedBoard = fixture.win(host, 14, fixture.map(), "22", first)
interrupted.actions = string.rep("2", paths.ACTIONS)
assert(interrupted:submit(interruptedBoard) == 1 and interrupted.submitted)
local chunk = key .. ".1.body.1"
love.filesystem.remove = function(name)
  if name == chunk or love.filesystem.isMissing(name) then return false end
  return remove(name)
end
pending.pump(state, first, 173, acknowledge)
print("Queue reachable after refused chunk removal", store.durable[key] ~= nil)
assert(store.durable[key] and store.durable[chunk] and not store.durable[key .. ".1.body.0"])
local failedFlushes = store.flushes
pending.pump(state, first, 174, acknowledge)
assert(store.flushes == failedFlushes, "unchanged refused chunk triggered another flush")
store:reload()
state = {}
love.filesystem.remove = function(name)
  if love.filesystem.isMissing(name) then return false end
  return remove(name)
end
pending.pump(state, other, 174, acknowledge)
assert(store.durable[chunk])
pending.pump(state, first, 175, acknowledge)
love.filesystem.remove = remove
assert(attemptsByLevel[14] == 1 and not store.durable[chunk])
for name in pairs(store.durable) do assert(name == "language", name) end
-- Refusing the small slot itself must leave an accepted marker for restart.
state, host.status = {}, "pending"
local short, shortBoard = fixture.win(host, 15, fixture.map(), "22", first)
assert(short:submit(shortBoard) == 1 and short.submitted)
love.filesystem.remove = function(name)
  if name == key .. ".1" then return false end
  return remove(name)
end
pending.pump(state, first, 176, acknowledge)
love.filesystem.remove = remove
assert(store.durable[key] == "1 1" and store.durable[key .. ".1"] == "done")
store:reload()
pending.pump({}, first, 177, acknowledge)
assert(attemptsByLevel[15] == 1)
for name in pairs(store.durable) do assert(name == "language", name) end
print("Refused chunk and slot deletions recover across restart without duplicate submissions")
-- A refused slot removal coincides with refusal to write the index. A
-- separate subsystem can flush staged changes before the game restarts.
state, host.status = {}, "pending"
local mixed, mixedBoard = fixture.win(host, 16, fixture.map(), "22", first)
assert(mixed:submit(mixedBoard) == 1 and mixed.submitted)
local write = love.filesystem.write
love.filesystem.remove = function(name)
  if name == key .. ".1" then return false end
  return remove(name)
end
love.filesystem.write = function(name, value)
  if name == key then return false end
  return write(name, value)
end
pending.pump(state, first, 178, acknowledge)
assert(love.filesystem.flush())
store:reload()
love.filesystem.remove, love.filesystem.write = remove, write
print("Queue reachable through refused removal and index write", store.durable[key] ~= nil)
assert(store.durable[key] == "1 1" and store.durable[key .. ".1"] == "done")
pending.pump({}, first, 179, acknowledge)
assert(attemptsByLevel[16] == 1)
for name in pairs(store.durable) do assert(name == "language", name) end
-- Conversely, a removed proof can be flushed before trimming the index.
-- An unreadable live slot must remain, and the next win must drain normally.
state, host.status = {}, "pending"
for number = 17, 18 do
  local path, board = fixture.win(host, number, fixture.map(), "22", first)
  assert(path:submit(board) == 1 and path.submitted)
end
store.writable = false
pending.pump(state, first, 180, acknowledge)
assert(love.filesystem.flush())
assert(store.durable[key] == "1 2" and not store.durable[key .. ".1"] and store.durable[key .. ".2"])
store:reload()
state, store.writable = {}, true
love.filesystem.read = function(name)
  if name ~= key .. ".2" then return storageRead(name) end
end
love.filesystem.remove = function(name)
  assert(name ~= key .. ".1", "confirmed empty slot removed twice")
  return remove(name)
end
pending.pump(state, first, 181, acknowledge)
pending.pump(state, first, 182, acknowledge)
assert(store.durable[key] == "2 2" and store.durable[key .. ".2"] and not attemptsByLevel[18])
love.filesystem.read, love.filesystem.remove = storageRead, remove
pending.pump(state, first, 183, acknowledge)
assert(attemptsByLevel[17] == 1 and attemptsByLevel[18] == 1)
for name in pairs(store.durable) do assert(name == "language", name) end
print("Interrupted index trim skips only confirmed empty slots")
-- Input waits for the local queue only. Next can replace the checkpoint
-- and a restart can discard memory before the first provider call.
state, host.status = {}, "done"
local beforeCalls = host.calls
for level = 19, 20 do
  local won, board = fixture.win(host, level, fixture.map(), "22", first)
  assert(won:submit(board, true) == 1 and won.submitted and won:save(board))
end
assert(host.calls == beforeCalls and store.durable[key] == "1 2")
store:reload()
state = {}
pending.pump(state, other, 190, host.submit)
assert(host.calls == beforeCalls)
host.status = "rejected"
pending.pump(state, first, 191, host.submit)
assert(host.submitted.level == 19 and host.records["local.path.best.19.0.meta"])
host.status = "done"
pending.pump(state, first, 192, host.submit)
assert(host.calls == beforeCalls + 2 and host.submitted.level == 20 and not store.durable[key])
local failed, board = fixture.win(host, 21, fixture.map(), "22", first)
store.writable, host.status = false, "pending"
assert(failed:submit(board, true) == 1 and not failed.submitted)
store.writable = true
assert(failed:retry(board, first, 193) and store.durable[key] == "1 1")
store:reload()
host.status = "done"
pending.pump({}, first, 194, host.submit)
assert(host.submitted.level == 21 and not store.durable[key])
print("Winning input queued two local proofs without provider calls, recovered after restart and refused writes")
os.exit(0)
