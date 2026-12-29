local shared = require("./shared_progress")
local account = require("./account")
local coinRecords = require("../shop/coin_records")
local collectibles = require("../shop/collectibles")
local results = require("./level_results")
local storage = require("../shop/storage")
local paths = require("../play/completion_path")
local joined = {}
local marker = coinRecords.guestMarker

-- Once a profile reserves the device guest, later signed-out wins belong
-- to the device alone. An unreadable marker cannot authorize a transfer.
function joined.guestTransferable()
  local taken, missing = storage.read(marker)
  if taken then return false end
  if missing then return true end
end

-- Entity can finish creating the first local key while a board is open.
-- Never carry the board over to a replacement account or a later sign-out.
function joined.continuesGuest(previous)
  if previous ~= "" or not account.temporary() or account.replaced() then return false end
  local taken, missing = storage.read(marker)
  return missing or taken == account.owner() or taken == "pending." .. account.owner()
end

local function sessions(view)
  local all = { view.progressSession, view.achievements.session, view.rewards.shared }
  for _, session in ipairs(coinRecords.sessions(view.coinRecords)) do all[#all + 1] = session end
  return all
end

-- Back off only on storage failure. An in-progress route scan still gets
-- its next batch on the next update, and an identity change wakes immediately.
local function waitForStorage(view)
  if view.now then
    view.joinStorage = { owner = account.owner(), source = account.replaced(), temporary = account.temporary(),
      campaign = view.campaign, at = view.now + 1 }
  end
  return false
end

-- Compares the records another identity earned on this device into the
-- current account. Every record must be ready, so a partial pass repeats.
local function take(view, owner, previous)
  -- A pickup must reach the source book before the import is acknowledged.
  if collectibles.pending(view.pendingCollectible, previous) then return waitForStorage(view) end
  local all = sessions(view)
  -- Waiting for a session to bind should not delay the first ready update.
  for _, session in ipairs(all) do
    if not session.bound or session.owner ~= owner then return false end
  end
  for _, session in ipairs(all) do
    if not shared.join(session, previous) then return waitForStorage(view) end
  end
  if previous ~= "" and not coinRecords.join(view.coinRecords, previous) then return waitForStorage(view) end
  if not collectibles.join(previous, owner) or not results.join(view, previous, owner) then return waitForStorage(view) end
  view.achievements.dirty = true
  return true
end

-- Journal the authorized source before acknowledging a join. Slow local
-- queue writes must not hold the chest or other profile records open.
local function proofs(view, owner, previous)
  local key = "earned.shovey.routes." .. owner .. ".v1"
  if view.routesOwner ~= owner then
    local source, missing = storage.read(key)
    if not source and not missing then return waitForStorage(view) end
    if source and (#source ~= 64 or source:find("[^0-9a-f]")) then return false end
    view.routesOwner, view.routesSource, view.joinPaths = owner, source, nil
  end
  -- Naming a temporary profile keeps its key. Remember that source before
  -- signup so a restart after promotion can still recover the winning routes.
  if account.temporary() then
    if not view.routesSource then
      if not storage.write(key, owner) then return waitForStorage(view) end
      view.routesSource = owner
    end
    return true
  end
  local source = view.routesSource
  if source and source ~= previous then
    if not view.joinPaths then
      local taken, missing = storage.read(marker)
      if not taken and not missing then return waitForStorage(view) end
      view.joinPaths = { owner = owner, previous = source, guest = taken == source, level = 1, slot = 0 }
    end
    local host = view.completionPath and view.completionPath.host or { read = storage.read, submit = account.completions }
    if not paths.adopt(host, view.joinPaths, view.campaign.count, view.now) then return false end
    if not storage.restore(key, nil) then return waitForStorage(view) end
    view.routesSource, view.joinPaths = nil, nil
  end
  if previous and previous ~= view.routesSource then
    if not storage.write(key, previous) then return waitForStorage(view) end
    view.routesSource = previous
  end
  return true
end

function joined.pump(view)
  local owner, previous = account.owner(), account.replaced()
  local wait = view.joinStorage
  if wait then
    if wait.owner == owner and wait.source == previous and wait.temporary == account.temporary() and
      wait.campaign == view.campaign and view.now and view.now < wait.at then return end
    view.joinStorage = nil
  end
  local ack = view.joinAck
  if ack then
    -- All files and the journal are already durable. Retry only the
    -- acknowledgement while the same two identities are still active.
    if ack.owner == owner and ack.source == previous and ack.temporary == account.temporary() and
      ack.campaign == view.campaign then
      if view.now and view.now < ack.at then return end
      if account.joined(previous) then view.joinAck = nil
      else ack.at = (view.now or 0) + 1 end
      return
    end
    view.joinAck = nil
  end
  if not owner or owner == "" then return end
  if not previous and view.routesOwner == owner then
    if account.temporary() then
      if view.continued == owner and view.routesSource then return end
    elseif view.checkedGuest == owner and not view.routesSource then return end
  end
  local pending
  -- A restart or signup can land between the wallet and the last record.
  -- Resume only for the reserved key or its explicit sign-in destination.
  if not account.temporary() and (previous or view.checkedGuest ~= owner) then
    local taken, missing = storage.read(marker)
    if not taken and not missing then return waitForStorage(view) end
    local source = previous or owner
    if taken == "pending." .. source then
      if not coinRecords.takeDevice(source) then return waitForStorage(view) end
      if not take(view, owner, "") then return end
      pending = source
    end
  end
  if previous and not take(view, owner, previous) then return end
  if not account.temporary() then
    -- A same-key promotion can arrive before the temporary profile wrote
    -- its journal. Keep the reservation until the source is durable. Only
    -- start scanning after the final marker authorizes guest routes.
    if pending then
      if not proofs(view, owner, pending) then return end
      if not storage.write(marker, pending) then return waitForStorage(view) end
    end
    view.checkedGuest = owner
    if not proofs(view, owner, previous) then return end
  elseif not view.routesSource or view.routesOwner ~= owner then
    if not proofs(view, owner) then return end
  end
  if previous and not account.joined(previous) then
    view.joinAck = { owner = owner, source = previous, temporary = account.temporary(),
      campaign = view.campaign, at = (view.now or 0) + 1 }
    return
  end
  -- Only the first temporary account inherits this device's old guest
  -- records. A later sign-out must not give them to another player.
  if not account.temporary() or view.continued == owner or view.coinRecords.taken ~= owner then return end
  local taken, missing = storage.read(marker)
  if not taken and not missing then return waitForStorage(view) end
  if not taken then return end
  if taken == "pending." .. owner then
    if not take(view, owner, "") then return end
    if not storage.write(marker, owner) then return waitForStorage(view) end
    taken = owner
  end
  view.continued = owner
  local path = view.completionPath
  if taken == owner and path.owner == "" then path.owner = owner end
end

return joined
