local json = require("../puzzle/json")
local account = {}
local provider, currentOwner, lastStatus, openingGuest, resolved
local temporary, replaced = false, nil
-- A browser menu asks for this status before each record it syncs. Entity answers
-- from its own state, which only changes when it is pumped, written to or shown.
local STATUS = '{"operation":"status"}'
local READS = { dew = "balance", gameShop = "status" }
local keepsStatus, keptStatus = false, nil

function account.install(value)
  provider, currentOwner, lastStatus, openingGuest, resolved = value, nil, nil, false, false
  temporary, replaced = false, nil
  keepsStatus, keptStatus = false, nil
end

local function identity(value)
  return type(value) == "string" and #value == 64 and not string.find(value, "[^0-9a-f]")
end

local function request(method, value)
  local asks = method == "records" and value == STATUS
  if asks and keptStatus then return keptStatus end
  local reply = '{"status":"unavailable"}'
  if provider and provider[method] then reply = provider[method](value) end
  if asks then keptStatus = keepsStatus and reply or nil
  elseif READS[method] ~= value and (method ~= "records" or not string.find(value, '^{"operation":"get"')) then keptStatus = nil end
  return reply
end

function account.levelRecords(value) return request("levelRecords", value) end
function account.records(value) return request("records", value) end
function account.dew(value) return request("dew", value) end
function account.gameCoins(value) return request("gameCoins", value) end
function account.shop(value) return request("gameShop", value) end
function account.leaderboard(value) return request("leaderboard", value) end
function account.completions(value) return request("completions", value) end
function account.publications(value) return request("publications", value) end

-- Only an initial local launch can start a guest while Entity is opening.
-- A later unavailable status must never reassign an existing profile's saves.
function account.openingGuest() return openingGuest end

-- Learn whose saves these are, without letting Entity work on them.
function account.check(localLaunch)
  if localLaunch and not resolved and currentOwner == nil then currentOwner, openingGuest = "", true end
  local status = account.records(STATUS)
  if status == lastStatus then return false end
  lastStatus = status
  temporary, replaced = false, nil
  local ok, value = pcall(json.decode, status)
  local owner = ok and type(value) == "table" and value.status == "done" and
    value.game_progress == "account-v1" and value.account
  if owner == "local" then owner = "" end
  if owner ~= "" and not identity(owner) then
    if not openingGuest then currentOwner = nil end
    return false
  end
  openingGuest, resolved = false, true
  local changed = currentOwner ~= owner
  currentOwner = owner
  temporary = owner ~= "" and value.temporary == true
  if owner ~= "" and identity(value.join) and value.join ~= owner then replaced = value.join end
  return changed
end

-- Entity's own work: whether it may have changed the account.
local function work()
  keptStatus = nil
  return not (provider and provider.pumpAccounts) or provider.pumpAccounts() ~= false
end

function account.pump(playing, localLaunch)
  work()
  if playing then return false end
  return account.check(localLaunch)
end

-- Called only after the local player has opened. A guest needs no remote
-- sync. Give a new key a short window to finish, then check once a second.
function account.background(view, playing)
  local now, page = view.now, view.page
  local guest = currentOwner == ""
  local result = page == "play" and not playing and view.game and view.game.won and
    view.completionPath and view.completionPath.submitted and not view.checkpointPending and not view.saveFailed
  -- While a new account takes over, only a browser waits between two checks: they
  -- would delay every picture.
  local steady = currentOwner == nil or guest or (temporary and view.continued == currentOwner and not replaced)
  local menu = (page == "title" or page == "levels" or result) and (steady or view.web)
  keepsStatus = menu and view.web == true
  if not keepsStatus then keptStatus = nil end
  if menu and view.accountMenu == page and view.accountMenuOwner == currentOwner and now < view.accountPollAt then return false end

  -- Entity finishes pending writes even when starting another is disabled.
  -- Do not regenerate keys every two seconds on a storage-refusing device.
  if view.allowTemporary and not openingGuest and not playing and currentOwner ~= nil then
    local enable = not guest or not view.retryTemporaryAt or now >= view.retryTemporaryAt
    if not guest then
      view.retryTemporaryAt, view.keyStartedAt = nil, nil
    elseif enable then
      view.retryTemporaryAt, view.keyStartedAt = now + 30, now
    end
    if enable ~= view.temporaryEnabled then
      provider.temporaryAccounts(enable)
      view.temporaryEnabled = enable
    end
  end
  local changed
  if keepsStatus and not view.accountWorked then
    -- Entity's work fills this frame. Without news from it, look at the account
    -- in the next one.
    if work() then changed = account.check() else
      view.accountWorked = true
      return false
    end
  elseif keepsStatus then changed = account.check()
  else changed = account.pump(playing) end
  view.accountWorked = nil
  if view.temporaryEnabled and currentOwner == "" then
    provider.temporaryAccounts(false)
    view.temporaryEnabled = false
  end
  view.accountMenu = menu and not changed and page or nil
  view.accountMenuOwner = currentOwner
  local session = view.progressSession
  local settled = menu and steady and currentOwner ~= nil and session.owner == currentOwner and session.durable and
    ((guest and (not view.keyStartedAt or now - view.keyStartedAt >= 2)) or
     (session.hydrated and not session.dirty and not session.awaiting_ack and not session.sync_pending))
  local syncing = menu and session.syncing_since and session.owner == currentOwner and now - session.syncing_since or 0
  view.accountPollAt = now + (settled and 1 or math.max(0.1, math.min(1, syncing / 5)))
  return changed
end

-- An account Entity made by itself so this device's records can be compared
-- into the player's own account once they sign in.
function account.temporary() return temporary end

-- The account this one replaced, until its records are taken over: the temporary one
-- before a sign-in, or a deleted one before the account that stays on the device.
function account.replaced() return replaced end

function account.joined(previous)
  local ok, value = pcall(json.decode, account.records('{"operation":"joined","account":"' .. previous .. '"}'))
  if not ok or type(value) ~= "table" or value.status ~= "done" then return false end
  replaced, lastStatus = nil, nil
  return true
end

function account.editorOwner()
  local ok, value = pcall(json.decode, account.levelRecords('{"operation":"status"}'))
  if not ok or type(value) ~= "table" or value.status ~= "done" then return nil end
  local owner = value.account == "local" and "" or value.account
  if type(owner) ~= "string" or (owner ~= "" and (#owner ~= 64 or string.find(owner, "[^0-9a-f]"))) then return nil end
  return owner
end

function account.owner() return currentOwner end
return account
