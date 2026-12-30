local json = require("../puzzle/json")
local shared = { LIMIT = 4096, MERGE_WAIT = 30 }

local function decode(text)
  if type(text) ~= "string" then return nil end
  local ok, value = pcall(json.decode, text)
  if ok and type(value) == "table" then return value end
end

local function integer(value, minimum, maximum)
  return type(value) == "number" and value >= minimum and value <= maximum and value == math.floor(value)
end

function shared.gameValid(game)
  return type(game) == "string" and #game > 0 and #game <= 96 and not string.find(game, "[^%w._-]")
end

function shared.valid(record, game)
  return type(record) == "table" and shared.gameValid(record.game) and (not game or record.game == game) and
    integer(record.unlocked, 1, shared.LIMIT) and type(record.completed) == "string" and
    #record.completed <= shared.LIMIT and not string.find(record.completed, "[^01]") and
    (record.updated_at == nil or integer(record.updated_at, 0, 9007199254740991))
end

function shared.empty(game)
  assert(shared.gameValid(game), "invalid game progress name")
  return { game = game, unlocked = 1, completed = "", updated_at = 0 }
end

function shared.text(record)
  assert(shared.valid(record), "invalid earned progress")
  return string.format('{"game":"%s","unlocked":%d,"completed":"%s","updated_at":%.0f}',
    record.game, record.unlocked, record.completed, record.updated_at or 0)
end

function shared.same(left, right)
  return left.game == right.game and left.unlocked == right.unlocked and left.completed == right.completed
end

-- Add runs of earned marks, leaving untouched ranges and trailing padding
-- in the base record intact. Wallet additions may extend it to the last win.
local function addMarks(current, marks)
  if current == marks or marks == "" then return current end
  local parts, start, scan = nil, 1, 1
  while true do
    local first, last = string.find(marks, "1+", scan)
    if not first then break end
    if last > #current or string.find(string.sub(current, first, last), "0") then
      parts = parts or {}
      parts[#parts + 1] = string.sub(current, start, first - 1)
      local gap = first - math.max(start, #current + 1)
      if gap > 0 then parts[#parts + 1] = string.rep("0", gap) end
      parts[#parts + 1] = string.sub(marks, first, last)
      start = last + 1
    end
    scan = last + 1
  end
  if not parts then return current end
  parts[#parts + 1] = string.sub(current, start)
  return table.concat(parts)
end

function shared.merge(left, right)
  if not shared.valid(left) or not shared.valid(right, left.game) then return nil end
  -- A merge preserves the width of the longer document, including zeroes.
  local base, incoming = left.completed, right.completed
  if #base < #incoming then base, incoming = incoming, base end
  return { game = left.game, unlocked = math.max(left.unlocked, right.unlocked), completed = addMarks(base, incoming),
    updated_at = math.max(left.updated_at or 0, right.updated_at or 0) }
end

function shared.name(owner, game)
  if not shared.gameValid(game) or type(owner) ~= "string" or #owner > 64 or string.find(owner, "[^%w_-]") then return nil end
  return "earned." .. game .. "." .. (owner == "" and "guest" or "account." .. owner) .. ".v1"
end

function shared.new(game, host)
  return { record = shared.empty(game), host = host, owner = "", owner_known = false, available = false,
    bound = false, hydrated = false, dirty = false, durable = false, poll_at = 0, read_at = 0, now = 0 }
end

local function persist(session, pending, win)
  local host = session.host
  if not host.ready() then session.durable = false; return false end
  local name = shared.name(session.owner, session.record.game)
  if not name then return false end
  local text = '{"pending":' .. (pending and "true" or "false") .. ',"earned":' .. shared.text(session.record) .. '}'
  session.durable = false
  if not host.write(name, text) then return false end
  if win then
    win.progress = session
    return true
  end
  session.durable = host.flush()
  return session.durable
end

local deviceGuest = { account = "" }
-- Every record asks its host separately, but they all get the same answer.
local statusText, statusValue

local function status(session)
  if session.host.openingGuest and session.host.openingGuest() then return deviceGuest end
  -- Check the host on every poll, including the identity check before a put.
  local raw = session.host.service('{"operation":"status"}')
  if raw == session.statusText then return session.statusValue end
  local value = statusValue
  if raw ~= statusText then
    value = decode(raw)
    if value and value.account == "local" then value.account = "" end
    statusText, statusValue = raw, value
  end
  if not value or value.status ~= "done" or value.game_progress ~= "account-v1" or
    type(value.account) ~= "string" then return nil end
  if not shared.name(value.account, session.record.game) then return nil end
  session.statusText, session.statusValue = raw, value
  return value
end

local function bind(session, sparse)
  local host = session.host
  if not host.ready() or not host.flush() then return false end
  local text = host.read(shared.name(session.owner, session.record.game))
  if not text or text == "" then
    if not host.missing() then return false end
    session.record, session.dirty = shared.empty(session.record.game), false
    -- A confirmed missing wallet document already represents zero marks.
    -- The first change still has to persist before it can be published.
    if sparse then session.durable = true
    elseif not persist(session, false) then return false end
  else
    local saved = decode(text)
    if not saved or type(saved.pending) ~= "boolean" or not shared.valid(saved.earned, session.record.game) then return false end
    session.record, session.dirty, session.durable = saved.earned, saved.pending, true
  end
  session.bound = true
  return true
end

-- Startup already has a local identity. Bind fresh sessions from disk only.
-- The first background poll still checks the owner before any remote work.
function shared.openLocal(session, owner, sparse)
  if owner == nil or session.owner_known then return false end
  session.owner, session.owner_known = owner, true
  return bind(session, sparse)
end

function shared.merging(session)
  return session.available and session.owner_known and session.bound and session.owner ~= "" and
    not session.read_failed and session.merge_since and session.now - session.merge_since < shared.MERGE_WAIT and
    (not session.hydrated or session.sync_pending or session.settled_read)
end

-- Pending service requests can outlast many frames. New wins and owner
-- changes still reset the deadline immediately.
local pendingInterval = 0.25

-- Look often while a sync has just begun, and once a second when it takes
-- longer, as it does without a connection.
function shared.syncInterval(session, now)
  session.syncing_since = session.syncing_since or now
  return math.max(0.1, math.min(1, (now - session.syncing_since) / 5))
end

-- A progress or score document carries no owner. Confirm the current
-- profile before applying it or publishing local results.
function shared.confirmOwner(session, now)
  local identity = status(session)
  if identity and identity.account == session.owner then return true end
  session.available, session.read_at = false, 0
  session.poll_at = identity and 0 or now + pendingInterval
  return false
end

-- A refused local write is still pending. Do not repeat the entire status,
-- encoding and flush sequence on every frame while storage is unavailable.
local function retryStorage(session, now)
  -- A previous status cannot authorize dependent score or reward sync.
  session.available, session.poll_at = false, now + pendingInterval
  return 0
end

-- Answers 1 when a poll brought news, 0 otherwise.
function shared.changed(before, after)
  if before == after then return 0 end
  if not shared.same(before, after) or (before.updated_at or 0) ~= (after.updated_at or 0) then return 1 end
  return 0
end

-- A host that draws in the same thread sets shared.outOfTime, which answers
-- whether the current frame has no time left.
function shared.pump(session, now, playing, retireLegacy, batch)
  session.now = now
  if playing or now < session.poll_at then return 0 end
  -- Finish the bound owner's local write even while profile status is
  -- unavailable. Only remote requests need a fresh identity check.
  if session.bound and not session.durable then
    if batch then batch.remote = nil end
    if not persist(session, session.dirty) then return retryStorage(session, now) end
  end
  -- Adjacent idle polls on the same host can share one status reply.
  -- Consume it here and only pass it on when no host operation intervenes.
  local idle = batch and batch.host == session.host and session.bound and session.durable and session.hydrated
    and not session.dirty and not session.awaiting_ack and now < session.read_at and retireLegacy == false
  local remote = idle and batch.remote or status(session)
  if batch then batch.remote = nil end
  session.available = remote ~= nil
  if not remote then session.poll_at = now + 15; return 0 end
  if session.owner_known and session.owner ~= remote.account then
    local fresh = shared.new(session.record.game, session.host)
    for key in pairs(session) do session[key] = nil end
    for key, value in pairs(fresh) do session[key] = value end
    return 2
  end
  session.owner, session.owner_known = remote.account, true
  session.merge_since = session.merge_since or now
  if not session.bound and not bind(session, batch and batch.sparse) then return retryStorage(session, now) end
  if session.owner == "" then
    session.poll_at = now + 1
    return 0
  end
  local before = session.record
  local syncing = remote.sync == "syncing" or remote.sync == "pending"
  if session.sync_pending and not syncing then session.read_at, session.settled_read = 0, true end
  if remote.revision ~= nil and remote.revision ~= session.revision then session.read_at = 0 end
  session.revision, session.sync_pending = remote.revision, syncing
  if not syncing then session.syncing_since = nil end
  session.poll_at = now + (syncing and shared.syncInterval(session, now) or 1)

  if idle and now < session.read_at then batch.remote = remote end
  if not session.hydrated or now >= session.read_at or session.awaiting_ack then
    local reply = decode(session.host.service('{"operation":"get","kind":"game-progress","game":"' .. session.record.game .. '"}'))
    if not reply or reply.status == "pending" then session.poll_at = now + pendingInterval; return 0 end
    local incoming
    if reply.status == "missing" then incoming = shared.empty(session.record.game)
    elseif reply.status == "done" and shared.valid(reply.document, session.record.game) then incoming = reply.document end
    if not incoming then session.read_failed, session.poll_at = true, now + 15; return 0 end
    session.read_failed = false
    -- A revision can be for an unrelated record. Preserve the applied table
    -- and avoid another disk flush when the durable document is unchanged.
    local same = shared.same(before, incoming)
    local merged = same and (before.updated_at or 0) >= (incoming.updated_at or 0) and before or
      shared.merge(before, incoming)
    local needsPut = not same and not shared.same(merged, incoming)
    local write = session.dirty ~= needsPut or merged ~= before
    if (write or session.awaiting_ack) and not shared.confirmOwner(session, now) then return 0 end
    session.record, session.hydrated = merged, true
    session.read_at = now + 15
    session.dirty = needsPut
    session.awaiting_ack = false
    if write and not persist(session, session.dirty) then return retryStorage(session, now) end
    if not needsPut then session.retiring = true end
    if session.settled_read and not syncing then session.settled_read = false end
    -- Reading has filled this frame, so publish the record in a later one.
    if session.dirty and shared.outOfTime and shared.outOfTime() then
      session.poll_at = now
      return shared.changed(before, session.record)
    end
  end

  if session.dirty and session.hydrated then
    if not shared.confirmOwner(session, now) then return 0 end
    local request = '{"operation":"put","kind":"game-progress","schema":"entity.game-progress.v1","document":' .. shared.text(session.record) .. '}'
    local reply = decode(session.host.service(request))
    if reply and reply.status == "done" then
      session.awaiting_ack, session.read_at = true, 0
      session.poll_at = now
    elseif reply and reply.status == "pending" then session.poll_at = now + pendingInterval
    else session.poll_at = now + 15 end
  end
  if retireLegacy ~= false and session.retiring and not session.dirty and session.durable and
    remote.sync == "synced" and session.owner ~= "" and session.host.retire then
    session.retiring = not session.host.retire()
  end
  return shared.changed(before, session.record)
end

function shared.shouldPublish(won, newlyEarned)
  return won and newlyEarned
end

function shared.save(session, level, won, localOnly, win)
  if not won then return true end
  if not integer(level, 1, shared.LIMIT - 1) or not session.bound then return false end
  local marks = session.record.completed
  if not shared.shouldPublish(won, string.sub(marks, level, level) ~= "1") then
    if win and not session.durable then return persist(session, session.dirty, win) end
    return session.durable
  end
  local nextRecord = shared.empty(session.record.game)
  nextRecord.unlocked = session.record.unlocked
  nextRecord.updated_at = math.floor(session.now * 1000)
  marks = marks .. string.rep("0", math.max(0, level - #marks))
  nextRecord.completed = string.sub(marks, 1, level - 1) .. "1" .. string.sub(marks, level + 1)
  session.record, session.dirty = nextRecord, true
  if not persist(session, true, win) then retryStorage(session, session.now); return false end
  if session.owner == "" then return true end
  if localOnly then session.poll_at = 0; return true end
  local identity = status(session)
  if not identity or identity.account ~= session.owner then session.poll_at = 0; return false end
  session.poll_at = 0
  shared.pump(session, session.now, false)
  return session.durable
end

-- Adds several marks in one durable write. The next pump publishes them.
function shared.add(session, marks)
  if not session.bound or type(marks) ~= "string" or #marks >= shared.LIMIT or string.find(marks, "[^01]") then
    return false
  end
  -- Wallet records use fixed-width fields. An unused field contributes
  -- no marks, even when it contains thousands of padding zeroes.
  local current = session.record.completed
  local completed = addMarks(current, marks)
  if completed == current then return session.durable end
  local merged = { game = session.record.game, unlocked = session.record.unlocked,
    completed = completed, updated_at = math.max(session.record.updated_at or 0, math.floor(session.now * 1000)) }
  session.record, session.dirty = merged, true
  session.poll_at = 0
  return persist(session, true)
end

-- Takes over what another identity earned in the same game on this device.
-- Records are compared mark by mark, so nothing counts twice.
function shared.join(session, previous)
  if not session.bound or not session.durable then return false end
  local name = shared.name(previous, session.record.game)
  local text = name and session.host.read(name)
  if not text or text == "" then return name ~= nil and session.host.missing() end
  local saved = decode(text)
  if not saved or not shared.valid(saved.earned, session.record.game) then return false end
  local merged = shared.merge(session.record, saved.earned)
  if shared.same(merged, session.record) then return true end
  merged.updated_at = math.floor(session.now * 1000)
  session.record, session.dirty = merged, true
  session.poll_at = 0
  return persist(session, true)
end

function shared.restore(progress, record, limit)
  local changed = false
  local unlocked = math.min(record.unlocked, limit)
  if unlocked > progress.unlocked then progress.unlocked, changed = unlocked, true end
  local level = string.find(record.completed, "1", 1, true)
  while level do
    if not progress.completed[level] then progress.completed[level], changed = true, true end
    level = string.find(record.completed, "1", level + 1, true)
  end
  if changed then progress.completedRevision = (progress.completedRevision or 0) + 1 end
  return changed
end

return shared
