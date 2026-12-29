local shared = require("../game/profile/shared_progress")
local json = require("../game/puzzle/json")
local results = require("../game/profile/level_results")
local progress = require("../game/profile/progress")
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local fixtures = require("./test_support")
local gameId = "shovey.classic"
local campaign = fixtures.campaign()

local function newStorage()
  return { owner = "first", available = true, supported = true, ready = true, flush = true, sync = "synced",
    remote = {}, staged = {}, durable = {}, stats = { calls = 0, reads = 0, writes = 0, retired = 0 }, revision = 0 }
end

local function host(storage)
  local api = {}
  function api.service(request)
    storage.stats.calls = storage.stats.calls + 1
    local data = json.decode(request)
    if not storage.available then return '{"status":"unavailable"}' end
    if data.operation == "status" then
      return string.format('{"status":"done","account":"%s","sync":"%s","revision":%d%s}',
        storage.owner, storage.sync, storage.revision, storage.supported and ',"game_progress":"account-v1"' or '')
    end
    if data.operation == "put" then
      storage.stats.writes = storage.stats.writes + 1
      assert(data.kind == "game-progress" and data.schema == "entity.game-progress.v1" and shared.valid(data.document, gameId))
      if storage.pendingPut then return '{"status":"pending","request":7}' end
      storage.remote[storage.owner] = data.document
      storage.sync = "pending"
      return '{"status":"done"}'
    end
    assert(data.operation == "get" and data.kind == "game-progress" and data.game == gameId)
    storage.stats.reads = storage.stats.reads + 1
    if storage.pendingRead then return '{"status":"pending","request":9}' end
    if storage.failedRead then return '{"status":"unavailable"}' end
    local record = storage.remote[storage.owner]
    return record and '{"status":"done","document":' .. shared.text(record) .. '}' or '{"status":"missing"}'
  end
  function api.read(key)
    storage.lastMissing = not storage.staged[key]
    return storage.staged[key]
  end
  function api.write(key, value) storage.staged[key] = value; return true end
  function api.ready() return storage.ready end
  function api.missing() return storage.lastMissing end
  function api.flush()
    if not storage.flush then return false end
    for key, value in pairs(storage.staged) do storage.durable[key] = value end
    return true
  end
  function api.retire() storage.stats.retired = storage.stats.retired + 2; return true end
  return api
end

local function start(storage, at)
  local session = shared.new(gameId, host(storage))
  shared.pump(session, at, false)
  return session
end

local function step(session, now)
  for frame = 0, 5 do shared.pump(session, now + frame * 0.01, false) end
end

local function pending(storage, owner)
  local value = storage.durable[shared.name(owner, gameId)]
  return value and json.decode(value).pending
end

local function mark(record, level)
  return string.sub(record.completed, level, level) == "1"
end

local function remote(storage, unlocked, completed)
  storage.remote[storage.owner] = { game = gameId, unlocked = unlocked, completed = completed, updated_at = 0 }
end

local function activeBoard()
  local board = {}
  assert(engine.ShoveyLoad(campaign, board, 1))
  for direction = 0, 3 do
    if rules.ShoveyMove(board, direction) then return board end
  end
  error("expected a legal move on the first campaign board")
end

local function durableAndActive()
  local storage = newStorage()
  local board = activeBoard()
  local beforePlay = engine.ShoveySave(campaign, board)
  local localProgress = progress.ShoveyProgressNew()
  localProgress.unlocked = 40
  storage.ready = false
  local session = start(storage, 0)
  assert(not session.bound and storage.stats.reads == 0, "unavailable storage delays bind")
  storage.ready, storage.flush = true, false
  shared.pump(session, 1, false)
  assert(not session.bound and storage.stats.reads == 0, "flush must precede bind")
  storage.flush = true
  step(session, 2)
  assert(session.bound and session.record.unlocked == 1 and storage.stats.writes == 0 and localProgress.unlocked == 40,
    "device board selection cannot seed earned account progress")
  local calls = storage.stats.calls
  for move = 0, 99 do
    assert(shared.save(session, 1, false) and shared.pump(session, 20 + move, true) == 0)
  end
  assert(storage.stats.calls == calls and storage.stats.writes == 0 and engine.ShoveySave(campaign, board) == beforePlay,
    "active game and ordinary moves perform zero account operations")
  remote(storage, 40, "1")
  assert(shared.pump(session, 30, false) == 1)
  step(session, 30.1)
  assert(session.record.unlocked == 40 and storage.stats.writes == 0, "remote unlock merges without put")
  local selector = progress.ShoveyProgressNew()
  assert(shared.restore(selector, session.record, campaign.count) and selector.unlocked == 40 and selector.completed[1])
  storage.flush = false
  assert(not shared.save(session, 2, true) and not session.durable and storage.stats.writes == 0)
  assert(not shared.save(session, 2, true), "retry cannot acknowledge undurable completion")
  calls = storage.stats.calls
  shared.pump(session, 31, true)
  assert(storage.stats.calls == calls and not session.durable)

  local reopened = start(storage, 31)
  assert(not reopened.bound and storage.stats.writes == 0, "new session flushes staged data before bind")
  storage.flush = true
  step(reopened, 32)
  assert(reopened.bound and mark(reopened.record, 2) and storage.stats.writes == 1 and not reopened.dirty)
  assert(storage.remote.first.unlocked == 40 and reopened.durable and not pending(storage, "first"), "hydrate before retrying pending put")
  assert(shared.save(reopened, 2, true) and storage.stats.writes == 1, "duplicate win stays idempotent")

  shared.save(reopened, 8, true)
  storage.flush = false
  shared.pump(reopened, 33, false)
  assert(not reopened.durable and not shared.save(reopened, 8, true), "put acknowledgement must be flushed")
  storage.flush = true
  step(reopened, 34)
  assert(reopened.durable and not pending(storage, "first"))

  storage.pendingPut = true
  shared.save(reopened, 3, true)
  shared.save(reopened, 4, true)
  assert(pending(storage, "first") and reopened.dirty, "new win while a put is pending remains dirty")
  storage.pendingPut = false
  step(reopened, 40)
  step(reopened, 42)
  assert(not reopened.dirty and not pending(storage, "first") and mark(storage.remote.first, 4), "pending put cannot lose new win")

  storage.sync, reopened.poll_at = "synced", 0
  storage.stats.retired = 0
  shared.pump(reopened, 43, false, false)
  assert(storage.stats.retired == 0 and reopened.retiring, "legacy cleanup waits for independent device save")
  reopened.poll_at = 0
  shared.pump(reopened, 44, false, true)
  assert(storage.stats.retired == 2, "retire both legacy device records once safe")

  reopened = start(storage, 45)
  assert(mark(reopened.record, 4) and engine.ShoveySave(campaign, board) == beforePlay, "same-owner reset preserves active board and results")
  storage.available = false
  local writes = storage.stats.writes
  assert(not shared.save(reopened, 9, true) and storage.stats.writes == writes and reopened.dirty, "offline owner keeps local pending win")
  storage.available = true
  reopened = start(storage, 45.5)
  step(reopened, 45.6)
  assert(not reopened.dirty and mark(reopened.record, 9), "offline win survives same-owner restart")

  storage.owner = "second"
  writes = storage.stats.writes
  assert(not shared.save(reopened, 5, true) and storage.stats.writes == writes)
  assert(shared.pump(reopened, 46, false) == 2 and not reopened.available, "owner change invalidates binding")
  reopened = start(storage, 47)
  step(reopened, 47.1)
  assert(reopened.record.unlocked == 1 and storage.stats.writes == writes)
  shared.save(reopened, 1, true)
  step(reopened, 48)
  assert(storage.remote.second.unlocked == 1 and storage.remote.second.completed == "1", "account B starts from its own record")

  storage.owner, storage.sync = "", "local"
  reopened = start(storage, 49)
  local reads = storage.stats.reads
  writes = storage.stats.writes
  shared.save(reopened, 6, true)
  assert(storage.stats.writes == writes and storage.stats.reads == reads and pending(storage, ""), "guest save stays local")
  reopened = start(storage, 50)
  assert(reopened.record.unlocked == 1)
  storage.owner, storage.sync = "first", "synced"
  reopened = start(storage, 51)
  step(reopened, 51.1)
  assert(mark(reopened.record, 5) and not mark(reopened.record, 6), "account A and guest wins are isolated")

  storage.available = false
  session = start(storage, 52)
  assert(not shared.save(session, 40, true))
  storage.available, storage.supported = true, false
  session = start(storage, 53)
  assert(not session.available and not shared.save(session, 41, true))
end

local function mergeWait()
  local storage = newStorage()
  storage.pendingRead = true
  local loading = start(storage, 35)
  assert(shared.merging(loading), "pending signed-in read delays only the tips")
  storage.pendingRead = false
  remote(storage, 40, "1")
  loading.poll_at = 0
  step(loading, 36.5)
  assert(not shared.merging(loading) and loading.record.unlocked == 40)

  storage.remote.first, storage.sync = nil, "pending"
  loading = start(storage, 37)
  assert(shared.merging(loading), "missing during Entity sync still waits")
  storage.sync, loading.poll_at = "syncing", 0
  shared.pump(loading, 37.5, false)
  assert(shared.merging(loading))
  storage.sync, loading.poll_at = "synced", 0
  remote(storage, 40, "1")
  shared.pump(loading, 38, false)
  step(loading, 38.1)
  assert(loading.record.unlocked == 40 and not shared.merging(loading), "settled account re-reads merged data")
  loading.now, loading.sync_pending = 68, true
  assert(not shared.merging(loading), "tip wait times out after 30 seconds")

  storage.failedRead = true
  assert(not shared.merging(start(storage, 39)), "failed account get keeps tips available")
  storage.failedRead, storage.available = false, false
  assert(not shared.merging(start(storage, 54)), "offline account keeps tips available")
end

local function visibleRevision()
  local storage = newStorage()
  storage.sync = "syncing"
  remote(storage, 40, "1")
  local session = start(storage, 70)
  assert(session.hydrated and session.record.unlocked == 40, "account cache is available during sync")
  remote(storage, 45, "1")
  storage.revision = storage.revision + 1
  local mergedAt
  for frame = 1, 30 do
    local at = 71 + frame / 15
    if shared.pump(session, at, false) == 1 and session.record.unlocked == 45 then mergedAt = at; break end
  end
  assert(mergedAt and mergedAt - 71 <= 0.2 and storage.sync == "syncing", "new revision merges before background sync finishes")
  storage.sync = "synced"
  for frame = 1, 30 do shared.pump(session, 72 + frame / 15, false) end
  remote(storage, 46, "1")
  storage.revision = storage.revision + 1
  local writes = storage.stats.writes
  mergedAt = nil
  for frame = 1, 30 do
    local at = 80 + frame / 15
    if shared.pump(session, at, false) == 1 and session.record.unlocked == 46 then mergedAt = at; break end
  end
  assert(mergedAt and mergedAt - 80 <= 1.1 and storage.stats.writes == writes, "later revision merges within idle second")
end

local function localResults()
  local storage = newStorage()
  local disk = host(storage)
  local classic, island, first, second = "shovey.classic", "shovey.island", "first", "second"
  local calls = storage.stats.calls
  assert(not results.record(disk, classic, first, 83, 123, 0, true))
  assert(not results.record(disk, classic, "../bad", 83, 123, 10, true))
  assert(not results.record(disk, classic, first, 83, 123, 10, false))
  assert(results.record(disk, classic, first, 83, 123, 15, true))
  local best = results.get(disk, classic, first, 83, 123, 10)
  assert(best.best_moves == 15 and best.stars == 2 and best.score == 666)
  assert(results.record(disk, classic, first, 83, 123, 20, true))
  assert(results.get(disk, classic, first, 83, 123, 10).best_moves == 15)
  assert(results.record(disk, classic, first, 83, 123, 9, true))
  assert(results.get(disk, classic, first, 83, 123, 10).score == 1000)
  assert(results.get(disk, classic, second, 83, 123, 10).stars == 0)
  assert(results.get(disk, classic, "", 83, 123, 10).stars == 0)
  assert(results.get(disk, "shovey.editor", first, 83, 123, 10).stars == 0)
  assert(results.get(disk, classic, first, 84, 123, 10).stars == 0)
  assert(results.get(disk, classic, first, 83, 124, 10).stars == 0)
  assert(results.record(disk, classic, second, 83, 123, 5, true))
  best = results.get(disk, classic, second, 83, 123, 0)
  assert(best.stars == 1 and best.score == 0, "unknown par earns the completion star")
  storage.flush = false
  assert(not results.record(disk, classic, first, 83, 123, 1, true))
  storage.flush = true
  assert(results.get(disk, classic, first, 83, 123, 10).best_moves == 9 and storage.stats.calls == calls)

  assert(results.record(disk, classic, first, 1, 3097574224, 55, true))
  local key = results.key(classic, first, 1)
  local legacy = storage.durable[key]
  best = results.get(disk, classic, first, 1, 3097574224, 51)
  assert(best.best_moves == 55 and best.stars == 3 and best.score == 927 and storage.durable[key] == legacy)
  assert(results.record(disk, classic, first, 1, 3097574224, 78, true))
  best = results.get(disk, classic, first, 1, 3097574224, 51)
  assert(best.best_moves == 55 and best.stars == 3 and best.score == 927 and storage.durable[key] == legacy)
  assert(results.record(disk, classic, first, 1, 3097574224, 51, true))
  best = results.get(disk, classic, first, 1, 3097574224, 51)
  assert(best.best_moves == 51 and best.stars == 3 and best.score == 1000 and storage.stats.calls == calls)

  disk.write(results.key(classic, first, 83), '{"owner":"collision","pack":"shovey.classic","level":83,"board":123,"moves":1}')
  assert(not results.record(disk, classic, first, 83, 123, 2, true), "namespace collision cannot overwrite")
  assert(results.get(disk, classic, first, 83, 123, 10).stars == 0)
  assert(results.record(disk, classic, first, 1003, 456, 4, true))
  assert(results.get(disk, classic, first, 1003, 456, 0).stars == 1, "secret keeps independent result ID")
  assert(results.record(disk, island, first, 13, 913, 15, true))
  best = results.get(disk, island, first, 13, 913, 10)
  local expected = results.score(15, 10)
  assert(best.score == expected.score and best.stars == expected.stars and best.best_moves == 15)
  assert(results.record(disk, island, first, 13, 913, 30, true))
  assert(results.get(disk, island, first, 13, 913, 10).best_moves == 15)
  assert(results.get(disk, classic, first, 13, 913, 10).stars == 0)
  assert(results.get(disk, island, second, 13, 913, 10).stars == 0)
  assert(results.get(disk, island, first, 13, 914, 10).stars == 0 and storage.stats.calls == calls)
end

local function unchangedPolls()
  local storage = newStorage()
  storage.sync = "pending"
  local session = start(storage, 0)
  local calls = storage.stats.calls
  local decode, text = json.decode, shared.text
  local decoded, formatted = 0, 0
  json.decode = function(value)
    if value:find('"game_progress"', 1, true) then decoded = decoded + 1 end
    return decode(value)
  end
  shared.text = function(record) formatted = formatted + 1; return text(record) end
  for i = 1, 100 do assert(shared.pump(session, session.poll_at, false) == 0) end
  json.decode, shared.text = decode, text
  assert(storage.stats.calls == calls + 100 and decoded == 0 and formatted == 0)
  storage.revision = 1
  storage.remote.first = shared.empty(gameId)
  storage.remote.first.updated_at = 42
  assert(shared.pump(session, session.poll_at, false) == 1 and session.record.updated_at == 42)
  local applied = session.record
  local write, flush = session.host.write, session.host.flush
  session.host.write = function() error("unchanged revision rewrote progress") end
  session.host.flush = function() error("unchanged revision flushed storage") end
  storage.revision = 2
  assert(shared.pump(session, session.poll_at, false) == 0 and session.record == applied)
  assert(shared.pump(session, session.read_at, false) == 0 and session.record == applied)
  session.host.write, session.host.flush = write, flush
  storage.owner = "second"
  assert(shared.pump(session, session.poll_at, false) == 2)
end

local function interruptedAdoption()
  local storage = newStorage()
  storage.owner = ""
  local session = start(storage, 0)
  storage.ready = false
  assert(not shared.save(session, 3, true))
  storage.owner = "first"
  assert(shared.pump(session, 2, false) == 0 and mark(session.record, 3))
  storage.ready = true
  assert(shared.pump(session, 3, false) == 2 and pending(storage, ""))
  session = start(storage, 4)
  assert(shared.join(session, "") and shared.join(session, ""))
  step(session, 5)
  assert(mark(storage.remote.first, 3))
  storage.owner = "second"
  assert(not mark(start(storage, 6).record, 3))
end

local function sparseMerge()
  local left, right = shared.empty(gameId), shared.empty(gameId)
  left.completed = "1" .. string.rep("0", 4095)
  right.completed = string.rep("0", 4093) .. "11"
  left.unlocked, right.updated_at = 42, 88
  local sub, slices = string.sub, 0
  string.sub = function(text, first, last) slices = slices + 1; return sub(text, first, last) end
  local result = shared.merge(left, right)
  string.sub = sub
  assert(result.completed == "1" .. string.rep("0", 4092) .. "110")
  assert(result.unlocked == 42 and result.updated_at == 88 and shared.same(result, shared.merge(right, left)))
  print("String slices merging two sparse 4096 and 4095 mark profiles", slices)
  assert(slices < 10)
end

local function sparseAdd()
  local storage = newStorage()
  local session = start(storage, 0)
  local initial = session.record
  assert(shared.add(session, string.rep("0", 4095)) and session.record == initial and not session.dirty)
  assert(not shared.add(session, "1x") and not shared.add(session, string.rep("0", 4096)))
  local expected = ""
  for _, marks in ipairs({ "0011000010000", "011111000001011", "0100", "1010101",
      string.rep("0", 4011) .. "1", "10001" .. string.rep("0", 4089) .. "1" }) do
    local book = shared.empty(gameId)
    book.completed = marks
    local union = {}
    for i = 1, math.max(#expected, #marks) do
      union[i] = (expected:sub(i, i) == "1" or marks:sub(i, i) == "1") and "1" or "0"
    end
    expected = table.concat(union)
    assert(shared.merge(session.record, book).completed == expected)
    assert(shared.merge(book, session.record).completed == expected)
    expected = expected:gsub("0+$", "")
    assert(shared.add(session, marks) and session.record.completed == expected)
    local applied = session.record
    assert(shared.add(session, marks) and session.record == applied)
  end
  assert(#expected == 4095 and pending(storage, "first"))
  step(session, 2)
  assert(storage.stats.writes == 1 and storage.remote.first.completed == expected)
end

local function slowService()
  local storage = newStorage()
  storage.pendingRead = true
  local session = start(storage, 0)
  for frame = 1, 120 do shared.pump(session, frame / 60, false) end
  local reads = storage.stats.reads
  storage.pendingRead, storage.pendingPut = false, true
  shared.pump(session, 3, false)
  assert(shared.save(session, 2, true) and pending(storage, "first"))
  for frame = 1, 120 do shared.pump(session, 3 + frame / 60, false) end
  local writes = storage.stats.writes
  print("Pending progress over two seconds", reads, writes)
  storage.pendingPut = false
  step(session, 6)
  assert(mark(storage.remote.first, 2) and not pending(storage, "first"))
  assert(reads >= 2 and reads <= 9 and writes >= 2 and writes <= 9, "pending calls repeated at frame rate")
end

local function refusedStorage()
  local storage = newStorage()
  storage.flush = false
  local session = start(storage, 0)
  for frame = 1, 119 do shared.pump(session, frame / 60, false) end
  local binds = storage.stats.calls
  assert(not session.bound and storage.stats.reads == 0)
  storage.flush = true
  step(session, 2)
  assert(session.bound and session.durable)
  local flush, attempts = session.host.flush, 0
  session.host.flush = function() attempts = attempts + 1; return flush() end
  storage.flush = false
  assert(not shared.save(session, 2, true))
  for frame = 1, 119 do shared.pump(session, 2.05 + frame / 60, false) end
  assert(not session.durable and storage.stats.writes == 0)
  local saves = attempts
  storage.owner, session.poll_at = "second", 0
  for frame = 0, 119 do shared.pump(session, 4.05 + frame / 60, false) end
  assert(session.owner == "first" and mark(session.record, 2) and not storage.remote.second)
  assert(not session.available, "stale status could allow scores to sync under the next owner")
  require("../game/profile/best_moves").pump({ progressSession = session, now = 6.05 }, false)
  print("Refused progress bind, save and switch attempts in two seconds", binds, saves, attempts - saves)
  assert(binds <= 9 and saves <= 9 and attempts - saves <= 9)
  storage.flush = true
  assert(shared.pump(session, 7, false) == 2 and pending(storage, "first"))
  step(session, 8)
  assert(session.bound and session.owner == "second" and not mark(session.record, 2))
  storage.owner = "first"
  session = start(storage, 9)
  step(session, 10)
  assert(mark(storage.remote.first, 2) and storage.stats.writes == 1 and not storage.remote.second)
end

-- Once bound, the record already knows its local destination. A profile
-- outage must not hold a recovered disk write until the service returns.
local function offlineRecovery()
  for _, owner in ipairs({ "", "first" }) do
    local storage = newStorage()
    storage.owner = owner
    local session = start(storage, 0)
    storage.ready, storage.available = false, false
    assert(not shared.save(session, 3, true) and not session.durable)
    local calls = storage.stats.calls
    for frame = 1, 59 do shared.pump(session, frame / 60, false) end
    storage.ready = true
    shared.pump(session, 1, false)
    print("Offline retry durable, status calls", session.durable, storage.stats.calls - calls)
    assert(session.durable and pending(storage, owner) and storage.stats.calls == calls + 1)
    assert(storage.stats.writes == 0)
    storage.available = true
    storage.owner = "second"
    assert(not mark(start(storage, 2).record, 3))
    storage.owner = owner
    local reopened = start(storage, 3)
    assert(mark(reopened.record, 3))
    step(reopened, 4)
    assert(storage.stats.writes == (owner == "" and 0 or 1) and not storage.remote.second)
  end
end

-- The profile can change between the status and document callbacks. A
-- different owner's document must neither add wins nor acknowledge a put.
local function switchDuringRead()
  for _, acknowledge in ipairs({ false, true }) do
    local storage = newStorage()
    local session = start(storage, 0)
    if acknowledge then
      assert(shared.save(session, 3, true) and session.awaiting_ack)
      storage.remote.second = storage.remote.first
    else
      storage.remote.second = { game = gameId, unlocked = 22, completed = "001" }
    end
    local old = storage.durable[shared.name("first", gameId)]
    local service = session.host.service
    session.host.service = function(request)
      if request:find('"operation":"get"', 1, true) then storage.owner = "second" end
      return service(request)
    end
    local change = shared.pump(session, 20, false)
    print("Profile switch during read, awaiting receipt / applied change", acknowledge, change)
    assert(change == 0 and not session.available and session.owner == "first")
    assert(storage.durable[shared.name("first", gameId)] == old and pending(storage, "first") == acknowledge)
    assert(mark(session.record, 3) == acknowledge and session.record.unlocked == 1)
    assert(shared.pump(session, 20.01, false) == 2)
    shared.pump(session, 20.02, false)
    assert(session.owner == "second" and mark(session.record, 3))
    assert(storage.stats.writes == (acknowledge and 1 or 0))
  end
end

-- A win earned after adoption can be durable before any service call.
-- Switch profiles before the first poll, then reopen the original one.
local function backgroundWin()
  local storage = newStorage()
  local session = start(storage, 0)
  local calls = storage.stats.calls
  storage.available = false
  assert(shared.save(session, 2, true, true) and pending(storage, "first"))
  assert(session.poll_at == 0 and storage.stats.calls == calls)
  storage.flush = false
  assert(not shared.save(session, 3, true, true) and not session.durable)
  assert(storage.stats.calls == calls)
  storage.owner, storage.flush, storage.available = "second", true, true
  assert(shared.pump(session, 1, false) == 2)
  step(session, 2)
  assert(session.owner == "second" and session.record.completed == "" and storage.stats.writes == 0)
  storage.owner = "first"
  remote(storage, 2, "1")
  local restored = start(storage, 3)
  step(restored, 4)
  assert(restored.record.completed == "111" and storage.remote.first.completed == "111")
  assert(not storage.remote.second and storage.stats.writes == 1 and not pending(storage, "first"))
end

local function repeatedScores()
  local marks, guests, profiles = {}, {}, {}
  local owner = string.rep("a", 64)
  local bxor, calls = bit.bxor, 0
  bit.bxor = function(a, b) calls = calls + 1; return bxor(a, b) end
  for level = 1, campaign.count do
    marks[level] = progress.ShoveyBoardMark(campaign, level)
    guests[level] = results.key(gameId, "", level)
    profiles[level] = results.key(gameId, owner, level)
  end
  local cold = calls
  for level = 1, campaign.count do
    assert(marks[level] == progress.ShoveyBoardMark(campaign, level))
    assert(guests[level] == results.key(gameId, "", level))
    assert(profiles[level] == results.key(gameId, owner, level))
  end
  bit.bxor = bxor
  print("Board and score bytes hashed", campaign.count, cold, calls - cold)
  assert(calls == cold)
  local edited = { boards = { campaign.boards[1] } }
  assert(progress.ShoveyBoardMark(edited, 1) == marks[1])
  edited.boards[1] = campaign.boards[2]
  assert(progress.ShoveyBoardMark(edited, 1) == marks[2] and marks[1] ~= marks[2])
  assert(results.key(gameId, "other", 1) ~= profiles[1])
  assert(results.key(gameId, "", 1) == guests[1])
end

local failed = false
for _, test in ipairs({ repeatedScores, backgroundWin, switchDuringRead, offlineRecovery, refusedStorage, slowService, sparseMerge, sparseAdd, interruptedAdoption, durableAndActive, mergeWait, visibleRevision, localResults, unchangedPolls }) do
  local ok, detail = pcall(test)
  if not ok then print(detail); failed = true end
end
assert(not failed, "shared progress lifecycle failed")
print("Shared progress: active boards, durable wins and pending acknowledgements, account/guest isolation, hydration, merge timing and local scores passed")
