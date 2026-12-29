local account = require("../game/profile/account")
local joined = require("../game/profile/joined_account")
local storage = require("../game/shop/storage")
local first, other = string.rep("a", 64), string.rep("b", 64)
local status, adopted, missing
account.install({ records = function() return status end })
local read = storage.read
storage.read = function(name)
  assert(name == "earned.shovey.guest-adopted.v1")
  return adopted, missing
end
local function bind(owner, temporary, previous)
  status = '{"status":"done","game_progress":"account-v1","account":"' .. owner ..
    '","temporary":' .. tostring(temporary) .. ',"join":"' .. (previous or "") .. '"}'
  account.pump()
end
bind(first, true)
missing = true
assert(joined.guestTransferable() == true)
assert(joined.continuesGuest(""))
assert(not joined.continuesGuest(other))
missing = false
assert(joined.guestTransferable() == nil)
assert(not joined.continuesGuest(""))
adopted = "pending." .. first
assert(joined.guestTransferable() == false)
adopted = first
assert(joined.guestTransferable() == false)
assert(joined.continuesGuest(""))
bind(other, true)
assert(not joined.continuesGuest(""))
adopted, missing = nil, true
bind(other, false)
assert(not joined.continuesGuest(""))
bind(other, true, first)
assert(not joined.continuesGuest(""))
print("Guest transition preserves the first local profile only, including retries and unreadable storage")

-- A different profile should be checked even inside a failed read's delay.
local waiting, readsByOwner = { now = 0 }, 0
storage.read = function(name)
  assert(name == "earned.shovey.routes." .. account.owner() .. ".v1")
  readsByOwner = readsByOwner + 1
  return nil, false
end
bind(first, true)
joined.pump(waiting)
waiting.now = 0.1
joined.pump(waiting)
assert(readsByOwner == 1)
bind(other, true)
joined.pump(waiting)
assert(readsByOwner == 2)
local records = require("../game/shop/coin_records")
local chest = require("../game/shop/daily_chest")
local coins = require("../game/shop/completion_coins")
-- Restore the real storage adapter for a synthetic disk.
storage.read = read
local function refusedChest()
  local device = require("./shop_storage_fixture").new()
  bind("", false)
  assert(chest.claim(20000))
  device.owner = first
  bind(first, true)
  local state = records.new({})
  state.at = 10
  local pending = { coinRecords = state, campaign = { count = 3 } }
  local readFile, writeFile = love.filesystem.read, love.filesystem.write
  local attempts, checks = 0, 0
  love.filesystem.read = function(name)
    if name == records.guestMarker then checks = checks + 1 end
    return readFile(name)
  end
  love.filesystem.write = function(name, value)
    if name == "earned.shovey.daily-chest.account." .. first .. ".v1" then
      attempts = attempts + 1
      return false
    end
    return writeFile(name, value)
  end
  for frame = 0, 119 do
    pending.now = frame / 60
    assert(not records.pump(state, pending.now, false))
    joined.pump(pending)
  end
  print("Refused chest transfers and reservation reads over two seconds", attempts, checks)
  assert(attempts <= 7 and checks <= attempts + 1 and not pending.continued)
  assert(chest.read("").days == 1 and chest.read(first).days == 0)
  love.filesystem.read, love.filesystem.write = readFile, writeFile
  assert(records.pump(state, 3, false) and state.taken == first)
  assert(chest.read("").days == 0 and chest.read(first).days == 1)
end
refusedChest()
local store = require("./shop_storage_fixture").new()
local state = records.new({})
state.at = 1
bind("", false)
assert(chest.claim(20000) and coins.award(3, "") == 15)
store.owner = first
bind(first, true)
store.writable = false
assert(not records.pump(state, 0.1, false) and not state.taken)
store.writable = true
local save = love.filesystem.write
love.filesystem.write = function(name, text)
  if name == "earned.shovey.daily-chest.account." .. first .. ".v1" then return false end
  return save(name, text)
end
assert(not records.pump(state, 0.15, false) and not state.taken)
assert(store.durable[records.guestMarker] == "pending." .. first and coins.total(first) == 15)
love.filesystem.write = save
store:reload()
store.owner = other
bind(other, true)
assert(not joined.continuesGuest(""))
assert(not records.pump(state, 0.16, false) and chest.load().days == 0 and chest.read("").days == 1)
store.owner = first
bind(first, true)
assert(joined.continuesGuest(""))
assert(records.pump(state, 0.2, false) and state.taken == first)
assert(chest.claim(20001) and chest.load().coins == 45 and coins.total(first) == 15)
assert(storage.write(records.guestMarker, first))
store:reload()
store.owner = ""
assert(chest.claim(20002) and coins.award(6, "") == 15)
store.owner = other
bind(other, true)
assert(not records.pump(state, 0.3, false))
assert(chest.load().days == 0 and coins.total(other) == 0 and coins.total("") == 15)
print("Guest wallet adopted before next poll, with retry and later profile isolation")

-- Resume after Entity has acknowledged the join and the app has restarted.
local fixture = require("./completion_path_fixture")
local disk = fixture.new()
fixture.win(disk, 1, fixture.map(), "22", "")
fixture.win(disk, 2, fixture.map(), "22", first)
fixture.win(disk, 3, fixture.map(), "22", other)
-- The first guest has already been adopted. A later signed-out player wins
-- before the original temporary account signs in or finishes signup.
disk.guestTransferable = joined.guestTransferable
fixture.win(disk, 3, fixture.map(), "22", "")
local later = require("../game/play/completion_path").decode(disk.read("local.path.best.3.1.meta"))
assert(later.device_only and later.owner == "" and disk.read("local.path.best.3.1.a.0") == "22")
for key, value in pairs(disk.records) do assert(storage.write(key, value)) end
local key = "earned.shovey.routes." .. other .. ".v1"
local shared = require("../game/profile/shared_progress")
local host = require("../game/profile/local_records").host()
local json = require("../game/puzzle/json")
local acknowledged, ackCalls, allowAck = false, 0, false
account.install({ records = function(raw)
  local request = json.decode(raw)
  if request.operation == "status" then return status end
  if request.operation == "joined" then
    assert(request.account == first and store.durable[key] == first)
    ackCalls = ackCalls + 1
    if not allowAck then return '{"status":"pending"}' end
    acknowledged = true
    return '{"status":"done"}'
  end
  assert(request.operation == "get")
  return '{"status":"pending"}'
end, completions = disk.submit })
bind(other, false, first)
local function session(game)
  local value = shared.new(game, host)
  shared.pump(value, 1, false)
  return value
end
local view = { campaign = { count = 3 }, progressSession = session("shovey.classic"),
  rewards = { shared = session("shovey.rewards") }, achievements = { session = session("shovey.achievements") },
  coinRecords = records.new(host), levelResultsHost = host }
records.pump(view.coinRecords, 1, false)
local function refusedJoinRead()
  local readFile, attempts = love.filesystem.read, 0
  local path = "collectibles.v1." .. first
  assert(storage.write(path, string.rep("0", 64)))
  love.filesystem.read = function(name)
    if name == path then attempts = attempts + 1; return nil end
    return readFile(name)
  end
  for frame = 0, 119 do
    view.now = frame / 60
    joined.pump(view)
  end
  love.filesystem.read = readFile
  print("Refused collection reads while signing in over two seconds", attempts)
  assert(attempts == 2 and ackCalls == 0 and not store.durable[key])
end
refusedJoinRead()
local write, attempts = love.filesystem.write, 0
love.filesystem.write = function(name, text)
  if name == key then attempts = attempts + 1; return false end
  return write(name, text)
end
for frame = 0, 119 do
  view.now = 2 + frame / 60
  joined.pump(view)
end
print("Route journal writes in two seconds of refused storage", attempts)
assert(attempts == 2 and not acknowledged and account.replaced() == first and disk.calls == 0)
love.filesystem.write = write
view.now = 4
joined.pump(view)
assert(not acknowledged and account.replaced() == first and store.durable[key] == first)
local readJoin, joinReads = love.filesystem.read, 0
love.filesystem.read = function(name) joinReads = joinReads + 1; return readJoin(name) end
for frame = 1, 120 do
  view.now = 4 + frame / 60
  joined.pump(view)
end
love.filesystem.read = readJoin
print("Pending join over two seconds, acknowledgements and repeated reads", ackCalls, joinReads)
assert(ackCalls == 3 and joinReads == 0 and not acknowledged and disk.calls == 0)
view.now, allowAck = 7, true
joined.pump(view)
assert(acknowledged and not account.replaced() and disk.calls == 0)
store:reload()
view = { campaign = { count = 3 } }
bind(other, false)
disk.status = "pending"
view.now = 10
joined.pump(view)
assert(disk.calls == 1 and disk.submitted.level == 1 and store.durable[key] == first)
local readProof, reads = love.filesystem.read, 0
love.filesystem.read = function(name)
  if name:find("local.path.best.", 1, true) then reads = reads + 1 end
  return readProof(name)
end
for frame = 1, 120 do
  view.now = 10 + frame / 60
  joined.pump(view)
end
love.filesystem.read = readProof
print("Two seconds of pending transfer, total submissions and repeated proof reads", disk.calls, reads)
assert(disk.calls == 3 and reads == 0 and store.durable[key] == first)
local pendingCalls = disk.calls
store.owner = first
bind(first, false)
joined.pump(view)
assert(disk.calls == pendingCalls)
store:reload()
store.owner = other
bind(other, false)
disk.status = "done"
view = { campaign = { count = 3 } }
for i = 1, 3 do joined.pump(view) end
print("Routes transferred after a later guest win", disk.calls - pendingCalls, disk.submitted.level)
assert(disk.calls == pendingCalls + 2 and disk.submitted.level == 2 and disk.submitted.expected_owner == other)
assert(not store.durable[key])
print("Route transfer resumes after restart only for the signed destination")
-- Signup keeps the same key, so Entity has no replaced owner to report.
local promotion = "earned.shovey.routes." .. first .. ".v1"
store.owner = first
bind(first, true)
view = { campaign = { count = 3 }, continued = first }
joined.pump(view)
joined.pump(view)
assert(store.durable[promotion] == first and disk.calls == pendingCalls + 2)
store:reload()
bind(first, false)
view = { campaign = { count = 3 } }
for i = 1, 3 do joined.pump(view) end
assert(disk.calls == pendingCalls + 4 and disk.submitted.expected_owner == first and disk.submitted.level == 2)
assert(not store.durable[promotion])
joined.pump({ campaign = { count = 3 } })
assert(disk.calls == pendingCalls + 4)
print("Same-key promotion resumes once after restart and excludes unrelated routes")
-- A signed transfer can move past a delayed guest receipt only after the
-- destination's local queue has durably accepted the exact request.
local wins = require("../game/profile/pending_wins")
local queued = {}
store.owner = other
bind(other, false)
assert(storage.write(key, first))
view = { now = 20, campaign = { count = 3 }, completionPath = { host = {
  read = storage.read, submit = account.completions,
  defer = function(owner, request) return wins.add(queued, owner, request) end,
} } }
disk.status = "pending"
joined.pump(view)
assert(disk.submitted.level == 1)
store.writable, view.now = false, 21
joined.pump(view)
assert(store.durable[key] == first and disk.submitted.level == 1)
store.writable, view.now = true, 22
joined.pump(view)
assert(disk.submitted.level == 2, "delayed guest receipt blocked the temporary win")
disk.status, view.now = "done", 23
for i = 1, 3 do joined.pump(view) end
assert(not store.durable[key])
store:reload()
local count = disk.calls
wins.pump({}, first, 24, disk.submit)
assert(disk.calls == count)
wins.pump({}, other, 24, disk.submit)
assert(disk.calls == count + 1 and disk.submitted.level == 1 and disk.submitted.expected_owner == other)
wins.pump({}, other, 25, disk.submit)
assert(disk.calls == count + 1)
print("Delayed guest proof survived transfer, write refusal and restart for the signed owner")
-- Blank wallets have thousands of padding positions but no earned marks.
store.owner = string.rep("c", 64)
bind(store.owner, false)
local puts, published, polls = 0, {}, 0
host.service = function(raw)
  local request = json.decode(raw)
  if request.operation == "status" then polls = polls + 1; return status end
  if request.operation == "put" then
    puts = puts + 1
    published[request.document.game] = request.document
    return '{"status":"done"}'
  end
  assert(request.operation == "get")
  local doc = published[request.game]
  if doc then return '{"status":"done","document":' .. shared.text(doc) .. '}' end
  return '{"status":"missing"}'
end
-- Pause after each wallet record on the result screen. No partial batch
-- may mix a previous owner's marks into the next profile.
do
  local function pause() return true end
  local split = records.new(host)
  local start = polls
  records.pump(split, 0, false, false, pause)
  assert(split.scan and split.scan.index == 2 and polls == start + 1)
  records.pump(split, 0.01, true, false, pause)
  assert(polls == start + 1 and split.scan.index == 2)
  local original = store.owner
  store.owner = other
  bind(other, false)
  records.pump(split, 0.02, false, false, pause)
  assert(split.scan.owner == other and split.scan.index == 2 and not split.levels.bound)
  store.owner = original
  bind(original, false)
  local n = #records.sessions(split)
  local before = polls
  for i = 1, n do
    records.pump(split, 0.02 + i / 60, false, false, pause)
    assert(polls == before + i and split.scan.index == i + 1)
  end
  records.pump(split, 0.5, false, false, pause)
  assert(not split.scan and puts == 0)
  for _, session in ipairs(records.sessions(split)) do
    assert(session.owner == original and session.hydrated and session.durable)
  end
  print("Wallet records spread across frames after switching profiles", n)
end
state = records.new(host)
local add = shared.add
shared.add = function() error("blank wallet tried to add marks") end
records.pump(state, 1, false)
local startPolls, emptyFiles = polls, 0
for _, session in ipairs(records.sessions(state)) do
  if store.durable[shared.name(store.owner, session.record.game)] then emptyFiles = emptyFiles + 1 end
end
for tick = 2, 3 do records.pump(state, tick, false) end
print("Wallet sessions, empty files, status calls over two idle ticks", #records.sessions(state), emptyFiles, polls - startPolls)
assert(emptyFiles == 0 and polls - startPolls == 2)
shared.add = add
assert(puts == 0 and state.hints.hydrated and state.shop.hydrated and state.bundles.hydrated)
assert(state.hints.record.completed == "" and state.shop.record.completed == "" and state.bundles.record.completed == "")
print("Blank wallet publishes no empty progress documents")
local wallet = require("../game/shop/shop_state")
assert(wallet.hintUse(1) and wallet.hintUse(1) and wallet.hintReward(1003))
records.pump(state, 4, false)
local hintFile = shared.name(store.owner, "shovey.wallet.hints")
assert(store.durable[hintFile] and json.decode(store.durable[hintFile]).pending and puts == 0)
for tick = 5, 6 do records.pump(state, tick, false) end
assert(not json.decode(store.durable[hintFile]).pending)
assert(puts == 1 and published["shovey.wallet.hints"].completed == "11" .. string.rep("0", 4009) .. "1")
-- An empty local wallet still has to receive the other device's marks.
local secondDevice = require("./shop_storage_fixture").new()
secondDevice.owner = store.owner
state = records.new(host)
for tick = 1, 3 do records.pump(state, tick, false) end
assert(puts == 1 and wallet.load() and wallet.hintFree(1) == 1 and wallet.hintFound(1003))
print("Sparse hint usage and last-level discovery synced to a blank second device without a duplicate put")
-- A first mark cannot leave the device until it is durable. A changed
-- provider identity between the poll and the put must stop publication.
local levels = state.levels
secondDevice.writable = false
assert(not shared.add(levels, "1") and not levels.durable)
records.pump(state, 4, false)
assert(puts == 1 and not levels.durable)
secondDevice.writable = true
local service, checks = host.service, 0
host.service = function(raw)
  if json.decode(raw).operation == "status" then
    checks = checks + 1
    if checks == 2 then return '{"status":"done","game_progress":"account-v1","account":"' .. other .. '"}' end
  end
  return service(raw)
end
records.pump(state, 5, false)
assert(checks >= 2 and puts == 1 and levels.durable and levels.dirty)
host.service = service
records.pump(state, 6, false)
assert(puts == 2 and published["shovey.wallet.levels"].completed == "1")
print("First mark waits for durability and a fresh owner check")
store = require("./shop_storage_fixture").new()
published = {}
bind("", false)
assert(chest.claim(20000) and coins.award(3, "") == 15)
store.owner = first
bind(first, true)
assert(records.reserveGuest(first))
-- A crash can follow the guest reservation before the temporary profile
-- has saved its route journal. A same-key signup has no previous owner.
for name, value in pairs(disk.records) do assert(storage.write(name, value)) end
local beforePromotion = disk.calls
store:reload()
bind(first, false)
local function reopenPromotion()
  view = { campaign = { count = 3 }, progressSession = session("shovey.classic"),
    rewards = { shared = session("shovey.rewards") }, achievements = { session = session("shovey.achievements") },
    coinRecords = records.new(host), levelResultsHost = host }
  records.pump(view.coinRecords, 1, false)
end
reopenPromotion()
local put = love.filesystem.write
local refusals = 0
love.filesystem.write = function(name, text)
  if name == "completion.coins.v1." .. first then refusals = refusals + 1; return false end
  return put(name, text)
end
for frame = 0, 119 do
  view.now = frame / 60
  joined.pump(view)
end
print("Refused guest wallet writes during promotion over two seconds", refusals)
assert(refusals == 2 and coins.total("") == 15 and coins.total(first) == 0)
view.now = 2
love.filesystem.write = put
view.pendingCollectible = { owner = "", index = 1 }
joined.pump(view)
assert(store.durable[records.guestMarker] == "pending." .. first and not store.durable[promotion])
require("../game/play/shovey_view").retryRewards(view)
assert(not view.pendingCollectible and not require("../game/shop/collectibles").found(1, first))
view.now = 3
love.filesystem.write = function(name, text) return name ~= promotion and put(name, text) end
joined.pump(view)
assert(store.durable[records.guestMarker] == "pending." .. first and disk.calls == beforePromotion)
love.filesystem.write = put
store:reload()
reopenPromotion()
for i = 1, 3 do joined.pump(view) end
assert(store.durable[records.guestMarker] == first and chest.load().days == 1 and coins.total(first) == 15)
assert(require("../game/shop/collectibles").found(1, first), "adoption skipped the pending guest item")
assert(chest.read("").days == 0 and coins.total("") == 0)
assert(disk.calls == beforePromotion + 2 and disk.submitted.expected_owner == first and disk.submitted.level == 2,
  "signup between guest reservation and route journal lost guest or temporary proof")
assert(not store.durable[promotion])
local writes = store.writes
joined.pump(view)
assert(store.writes == writes and disk.calls == beforePromotion + 2)
print("Signup after guest reservation recovers the wallet and two authorized routes once")
-- Fail after the destination flush, before the guest file is removed.
for _, name in ipairs({ "completion.coins.v1.guest", "earned.shovey.daily-chest.guest.v1", "shop.v1.guest" }) do
  store = require("./shop_storage_fixture").new()
  bind("", false)
  assert(chest.claim(20000) and coins.award(3, "") == 15 and wallet.load() and wallet.hintUse(1))
  store.owner = first
  bind(first, true)
  local remove = love.filesystem.remove
  love.filesystem.remove = function(path) return path ~= name and remove(path) end
  state = records.new({})
  state.at = 1
  assert(not records.pump(state, 0.1, false) and not state.taken and store.durable[name])
  love.filesystem.remove = remove
  store:reload()
  state = records.new({})
  state.at = 1
  assert(records.pump(state, 0.2, false) and state.taken == first)
  assert(not store.durable[name], "left duplicate guest record " .. name)
  assert(coins.total(first) == 15 and chest.load().days == 1 and wallet.load() and wallet.hintFree(1) == 2)
end
print("Guest removals resume after durable wallet writes")
-- Identical independent awards are not proof of a transfer. A new award
-- on either side of an interrupted move must also survive recovery.
for _, changed in ipairs({ "both", "", first }) do
  store = require("./shop_storage_fixture").new()
  bind("", false)
  assert(coins.award(3, "") == 15)
  store.owner = first
  bind(first, true)
  assert(records.reserveGuest(first))
  if changed == "both" then
    assert(coins.award(3, first) == 15)
  else
    local remove = love.filesystem.remove
    love.filesystem.remove = function() return false end
    assert(not records.takeDevice(first))
    love.filesystem.remove = remove
    store:reload()
    assert(coins.award(6, changed) == 15)
  end
  assert(records.takeDevice(first))
  assert(coins.total("") == (changed == "" and 30 or 15))
  assert(coins.total(first) == (changed == first and 30 or 15))
end
print("Independent or updated wallets survive cleanup")
-- A dense save exercises every group boundary, including the last level.
store = require("./shop_storage_fixture").new()
store.owner, published, puts = first, {}, 0
bind(first, false)
local dense = wallet.read(first)
dense.free = "2" .. string.rep("0123", 250) .. "123"
dense.loot = "0" .. string.rep("10", 501) .. "1"
assert(wallet.write(first, dense))
state = records.new(host)
for tick = 1, 3 do records.pump(state, tick, false) end
local expected = string.rep("000100110111", 250) .. "100110111" .. dense.loot:sub(2)
assert(puts == 1 and published["shovey.wallet.hints"].completed == expected)
assert(wallet.read(first).free == dense.free)
store = require("./shop_storage_fixture").new()
store.owner = first
published["shovey.wallet.hints"].completed = "000001010011100101110111"
state = records.new(host)
records.pump(state, 1, false)
assert(wallet.read(first).free == "001121223" .. string.rep("0", 995))
print("All eight hint groups and dense 1003-level saves passed")
os.exit(0)
