local json = require("../puzzle/json")
local account = {}
local provider, currentOwner, lastStatus
local temporary, replaced = false, nil

function account.install(value)
  provider, currentOwner, lastStatus = value, nil, nil
  temporary, replaced = false, nil
end

local function identity(value)
  return type(value) == "string" and #value == 64 and not string.find(value, "[^0-9a-f]")
end

local function request(method, value)
  if provider and provider[method] then return provider[method](value) end
  return '{"status":"unavailable"}'
end

function account.levelRecords(value) return request("levelRecords", value) end
function account.records(value) return request("records", value) end
function account.dew(value) return request("dew", value) end
function account.gameCoins(value) return request("gameCoins", value) end
function account.shop(value) return request("gameShop", value) end
function account.leaderboard(value) return request("leaderboard", value) end
function account.completions(value) return request("completions", value) end
function account.publications(value) return request("publications", value) end

function account.pump(playing)
  if provider and provider.pumpAccounts then provider.pumpAccounts() end
  if playing then return false end
  local status = account.records('{"operation":"status"}')
  if status == lastStatus then return false end
  lastStatus = status
  temporary, replaced = false, nil
  local ok, value = pcall(json.decode, status)
  if not ok or type(value) ~= "table" or value.status ~= "done" or value.game_progress ~= "account-v1" then currentOwner = nil; return false end
  local owner = value.account == "local" and "" or value.account
  if type(owner) ~= "string" or (owner ~= "" and not identity(owner)) then currentOwner = nil; return false end
  local changed = currentOwner ~= owner
  currentOwner = owner
  temporary = owner ~= "" and value.temporary == true
  if owner ~= "" and identity(value.join) and value.join ~= owner then replaced = value.join end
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
