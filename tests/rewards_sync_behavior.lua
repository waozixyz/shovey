local rewards = require("../game/shop/rewards")
-- The game ships with claims off; this checks syncing once the server can pay.
rewards.claimable = true
local shared = require("../game/profile/shared_progress")
local json = require("../game/puzzle/json")
local first, second = string.rep("a", 64), string.rep("b", 64)
local devices = { {}, {} }
local remote = {}
local device, account = 1, ""
local retired, missing, claim = 0, false, false
local host = {}
local flagReads, flagWrites = 0, 0

function host.read(name)
  if name:match("^reward%.") and name ~= "reward.owner" then flagReads = flagReads + 1 end
  local value = devices[device][name]
  missing = value == nil
  return value
end
function host.write(name, text)
  if name:match("^reward%.") and name ~= "reward.owner" then flagWrites = flagWrites + 1 end
  if name == "campaign" or name == "position" then retired = retired + 1; return false end
  devices[device][name] = text
  return true
end
function host.ready() return true end
function host.flush() return true end
function host.missing() return missing end
function host.retire() retired = retired + 2; return false end
function host.service(text)
  local request = json.decode(text)
  if request.operation == "status" then
    return '{"status":"done","game_progress":"account-v1","account":"' .. account .. '","sync":"' ..
      (account == "" and "local" or "synced") .. '"}'
  end
  if request.operation == "put" then
    assert(account ~= "" and shared.valid(request.document, "shovey.rewards"), "rewards-only ledger writes")
    remote[account] = remote[account] and shared.merge(remote[account], request.document) or request.document
    return '{"status":"done"}'
  end
  assert(account ~= "" and request.operation == "get" and request.game == "shovey.rewards")
  local record = remote[account]
  return record and '{"status":"done","document":' .. shared.text(record) .. '}' or '{"status":"missing"}'
end
function host.dew(request)
  if account == "" then return '{"status":"signin"}' end
  if claim and request == "claim:shovey.secret-chest" then return '{"status":"pending"}' end
  if claim and request == "claim-status" then
    return '{"status":"done","reward":"shovey.secret-chest","credited":true,"units":2000000,"balance":2000000}'
  end
  return '{"status":"failed"}'
end

local function pump(state, start, finish)
  for now = start, finish or start, 0.5 do rewards.pump(state, now) end
end

local state = rewards.new(host)
rewards.open(state, "chest", 1)
pump(state, 1)
assert(state.chest == 1 and not remote[first], "guest opening begins locally")
account = first
pump(state, 16, 18)
assert(state.chest == 1 and remote[first] and remote[first].completed == "1", "first sign-in preserves opened milestone")

device = 2
state = rewards.new(host)
pump(state, 20, 22)
assert(state.chest == 1, "second device reads opened chest")
claim = true
rewards.open(state, "chest", 23)
rewards.retry(state, "chest", 23)
pump(state, 23, 27)
assert(state.chest == 2 and remote[first].completed == "11", "claimed milestone follows opened")
claim = false

device = 1
state = rewards.new(host)
pump(state, 40, 42)
assert(state.chest == 2, "first device receives second device's claim")
devices[1].rewards = "r1:10"
state = rewards.new(host)
pump(state, 60, 62)
assert(state.chest == 2 and remote[first].completed == "11", "stale local save cannot undo synced claim")
flagReads, flagWrites = 0, 0
pump(state, 63, 72)
print("Ten settled reward refreshes, flag reads and writes", flagReads, flagWrites)
assert(flagReads <= 40 and flagWrites == 0)
-- Keep repairing lost flags and picking up late ones.
devices[1]["reward.chest.opened"] = nil
pump(state, 73, 74)
assert(devices[1]["reward.chest.opened"] == "1" and flagWrites == 1)
account = second
pump(state, 80, 82)
assert(state.chest == 0 and not remote[second], "another account starts unearned")
rewards.open(state, "chest", 83)
pump(state, 83, 86)
assert(remote[second] and remote[second].completed == "1", "new account earns its own chest")
state = rewards.new(host)
pump(state, 100, 102)
assert(state.chest == 1 and retired == 0, "restart retains new owner's chest without retiring unrelated campaign records")
print("Reward account sync: two devices, opened and claimed states, stale saves, owner isolation and campaign retention passed")
