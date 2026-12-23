local rewards = require("../game/shop/rewards")
local records = {}
local signedIn, pending, mode = false, nil, nil
local requests = { chest = 0, campaign = 0 }
local names = { chest = "shovey.secret-chest", campaign = "shovey.campaign-complete" }
local host = {}

function host.read(name) return records[name] end
function host.write(name, value) records[name] = value; return true end
function host.ready() return true end
function host.flush() return true end
function host.missing() return true end
function host.service() return '{"status":"unavailable"}' end
function host.dew(request)
  if request == "claim-status" and pending then
    local name = names[pending]
    if pending == "campaign" then
      pending = nil
      return '{"status":"done","reward":"' .. name .. '","credited":true,"units":100000000,"balance":100000000,"place":1}'
    end
    if mode == "ineligible" then return '{"status":"ineligible","reward":"' .. name .. '"}' end
    if mode == "malformed" then return '{"status":"done","reward":"' .. name .. '"}' end
    if mode == "duplicate" then return '{"status":"done","reward":"' .. name .. '","credited":false,"units":0,"balance":2000000}' end
    return '{"status":"done","reward":"' .. name .. '","credited":true,"units":2000000,"balance":2000000}'
  end
  for reward, name in pairs(names) do
    if request == "claim:" .. name then
      if not signedIn then return '{"status":"signin"}' end
      if mode == "failed" then return '{"status":"failed"}' end
      requests[reward] = requests[reward] + 1
      pending = reward
      return '{"status":"pending"}'
    end
  end
  return '{"status":"failed"}'
end

local state = rewards.new(host)
local function card() return rewards.card(state) end
local function pump(now) rewards.pump(state, now) end
local function reopen(now)
  rewards.close(state)
  rewards.open(state, "chest", now)
end

-- As shipped: the chest opens and stays opened, but nothing is offered or requested.
assert(rewards.claimable == false)
signedIn = true
reopen(1)
rewards.retry(state, "chest", 1)
pump(1)
assert(card().reward == "chest" and not card().empty and not card().signin and not card().failed)
rewards.close(state)
rewards.earn(state, "campaign", 2)
rewards.offer(state, "campaign")
rewards.retry(state, "campaign", 2)
pump(2)
assert(not card() and not pending and requests.chest == 0 and requests.campaign == 0 and records.rewards == "r1:11")
records, signedIn = {}, false
state = rewards.new(host)

-- Once the server can pay.
rewards.claimable = true

rewards.earn(state, "chest", 1)
assert(records.rewards == "r1:10")
pump(1)
assert(card().reward == "chest" and card().signin and not pending, "guest chest asks for sign-in")
reopen(2)
assert(card().reward == "chest" and not card().empty and state.chest == 1)
pump(2)
assert(card().signin, "reopening does not hide an unclaimed chest")
signedIn = true
pump(3)
assert(not pending, "claim waits for the retry window")
mode = "failed"
pump(7)
assert(state.chest == 1 and not pending, "failed claim preserves opened milestone")
mode = nil
reopen(8)
pump(8)
assert(pending == "chest" and state.claiming == "chest")
mode = "malformed"
pump(9)
assert(state.chest == 1 and records.rewards == "r1:10", "incomplete ledger reply cannot mark claimed")
mode = nil
rewards.retry(state, "chest", 10)
pump(10)
pump(11)
assert(not state.claiming and state.chest == 2 and records.rewards == "r1:20")
assert(card().reward == "chest" and not card().signin and card().amount == "2", "credited chest displays exact Dew")
local claimedRequests = requests.chest
reopen(20)
pump(21)
assert(card().empty and card().reward == "chest" and requests.chest == claimedRequests)
state = rewards.new(host)
pending = nil
reopen(100)
pump(100)
assert(state.chest == 2 and not pending and card().empty and card().reward == "chest", "relaunch does not claim again")

records = { rewards = "r1:10" }
state = rewards.new(host)
mode = "duplicate"
reopen(150)
pump(150)
pump(151)
assert(state.chest == 2 and card().empty and card().reward == "chest", "other device's claim displays empty")
records = { rewards = "r1:10" }
state = rewards.new(host)
mode = "ineligible"
reopen(160)
pump(160)
pump(161)
assert(card().failed and card().ineligible and state.chest == 1)
mode = nil
rewards.retry(state, "chest", 162)
assert(not card().failed and not card().ineligible)
pump(162)
pump(163)
assert(state.chest == 2 and not card().failed and not card().ineligible)

signedIn = false
rewards.earn(state, "campaign", 200)
rewards.close(state)
pump(200)
assert(not card() and state.campaign == 1 and requests.campaign == 0, "campaign reward waits for an explicit claim")
rewards.offer(state, "campaign")
assert(card().reward == "campaign" and not card().empty and not card().signin)
rewards.close(state)
rewards.offer(state, "campaign")
assert(not card(), "campaign card offers once per session")
signedIn = true
pump(210)
assert(requests.campaign == 0 and state.campaign == 1)
signedIn = false
rewards.open(state, "campaign", 220)
rewards.retry(state, "campaign", 220)
pump(220)
assert(card().signin and requests.campaign == 0)
signedIn = true
pump(226)
assert(requests.campaign == 1 and state.claiming == "campaign" and not card().signin)
pump(227)
assert(state.campaign == 2 and card().reward == "campaign" and card().amount == "100")
rewards.offer(state, "campaign")
pump(240)
assert(requests.campaign == 1)

signedIn = false
records = {}
state = rewards.new(host)
pump(300)
records["reward.chest.opened"] = "1"
pump(302)
assert(state.chest == 1, "late opened flag works without a local visit")
records.rewards = "r1:00"
state = rewards.new(host)
assert(state.chest == 1, "stale snapshot cannot close an opened chest")
reopen(303)
records["reward.chest.claimed"] = "1"
pump(304)
assert(state.chest == 2 and card().empty, "synced claim empties the chest in the open card")
records.rewards = "r1:10"
state = rewards.new(host)
assert(state.chest == 2, "older unclaimed save cannot undo the confirmed award")
print("Rewards: delayed sign-in, one claim, refusal and retry, exact Dew, durable flags and campaign offer passed")
