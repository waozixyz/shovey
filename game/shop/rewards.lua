local json = require("../puzzle/json")
local shared = require("../profile/shared_progress")
-- The server refuses every claim for these two rewards today. Until it can pay,
-- the game keeps what was opened but neither offers nor requests the Dew.
local rewards = { claimable = false }
local order, indices = { "chest", "campaign" }, { chest = 1, campaign = 2 }
local names = { chest = "shovey.secret-chest", campaign = "shovey.campaign-complete" }
local function flag(reward, suffix) return "reward." .. reward .. "." .. suffix end
local function decode(text)
  if type(text) ~= "string" then return nil end
  local ok, value = pcall(json.decode, text)
  if ok and type(value) == "table" then return value end
end
-- Legacy flags have one device-wide owner. Only a confirmed missing
-- marker can be reserved. Retry uncertain reads and unflushed writes.
local function legacyAccess(host, owner)
  local previous = host.read("reward.owner")
  if previous == nil then
    if not host.missing() then return nil end
    if owner == "" then return true end
    if not host.write("reward.owner", owner) then return nil end
  elseif previous ~= owner or owner == "" then
    return false
  end
  if host.flush() then return true end
end
local function reload(state)
  if not state.localAllowed then return end
  local text = state.host.read("rewards") or ""
  local legacy = string.match(text, "^r1:([012][012])$")
  for reward, at in pairs(indices) do
    local previous = state[reward]
    if legacy then state[reward] = math.max(state[reward], tonumber(string.sub(legacy, at, at))) end
    local opened, claimed = flag(reward, "opened"), flag(reward, "claimed")
    local hasOpened = state.host.read(opened) == "1"
    local hasClaimed = state.host.read(claimed) == "1"
    if hasOpened then state[reward] = math.max(state[reward], 1) end
    if hasClaimed then state[reward] = 2 end
    if state[reward] > 0 and not hasOpened then state.host.write(opened, "1") end
    if state[reward] == 2 and not hasClaimed then state.host.write(claimed, "1") end
    if previous < 2 and state[reward] == 2 and state.modal and state.modal.reward == reward then
      state.modal.empty, state.modal.signin, state.modal.amount = true, false, nil
    end
  end
end
function rewards.new(host)
  local state = { chest = 0, campaign = 0, host = host, localAllowed = legacyAccess(host, ""), owner = "", fresh = {}, asked = {}, offered = {}, nextAt = 0, refreshAt = 0 }
  state.shared = shared.new("shovey.rewards", host)
  reload(state)
  return state
end
function rewards.load(host)
  return rewards.new(host or require("../profile/local_records").host())
end
local function apply(state, session, publish)
  if state.owner ~= session.owner then
    state.localAllowed = legacyAccess(state.host, session.owner)
    if not state.localAllowed then state.chest, state.campaign = 0, 0 end
    state.owner = session.owner
  elseif state.localAllowed == nil then
    state.localAllowed = legacyAccess(state.host, session.owner)
  end
  local marks = session.record.completed
  for reward, at in pairs(indices) do
    local before, opened = state[reward], at * 2 - 1
    if string.sub(marks, opened, opened) == "1" then state[reward] = math.max(state[reward], 1) end
    if string.sub(marks, opened + 1, opened + 1) == "1" then state[reward] = 2 end
    if before < 2 and state[reward] == 2 and state.modal and state.modal.reward == reward then
      state.modal.empty, state.modal.signin, state.modal.amount = true, false, nil
    end
  end
  reload(state)
  if publish then
    for reward, at in pairs(indices) do
      for milestone = 1, state[reward] do shared.save(session, (at - 1) * 2 + milestone, true) end
    end
  end
end
function rewards.restoreLocal(state)
  if state.shared.bound then apply(state, state.shared, false) end
end
function rewards.sync(state, now)
  local session = state.shared
  local changed = shared.pump(session, now or 0, false, false)
  if changed == 2 then
    if state.owner ~= "" or not state.localAllowed then
      state.chest, state.campaign = 0, 0
      state.fresh, state.asked, state.offered, state.modal, state.claiming = {}, {}, {}, nil, nil
    end
    state.owner, state.localAllowed = "", nil
    return
  end
  if not session.available or not session.bound then return reload(state) end
  apply(state, session, session.owner ~= "")
end
local function save(state, now)
  local saved = true
  if state.localAllowed then
    saved = state.host.write("rewards", "r1:" .. state.chest .. state.campaign)
    for _, reward in ipairs(order) do
      if state[reward] > 0 then saved = state.host.write(flag(reward, "opened"), "1") and saved end
      if state[reward] == 2 then saved = state.host.write(flag(reward, "claimed"), "1") and saved end
    end
  else
    -- Later guests and other profiles cannot write the first owner's flags.
    local session = state.shared
    local bits = { [0] = "00", "10", "11" }
    saved = session.owner == state.owner and shared.add(session, bits[state.chest] .. bits[state.campaign])
  end
  rewards.sync(state, now or 0)
  return saved
end
function rewards.earn(state, reward, now)
  assert(indices[reward], "unknown reward")
  if state[reward] > 0 then return 0 end
  state[reward], state.fresh[reward], state.nextAt = 1, true, now or 0
  return save(state, now) and 1 or -1
end
function rewards.open(state, reward, now)
  rewards.earn(state, reward, now)
  state.modal = { reward = reward, empty = state[reward] == 2 }
  if state[reward] < 2 then state.fresh[reward], state.nextAt = true, now or 0 end
end
function rewards.retry(state, reward, now)
  if state[reward] == 2 then return end
  local card = state.modal
  if card then card.failed, card.ineligible = false, false end
  state.fresh[reward], state.asked[reward], state.nextAt = true, true, now or 0
end
function rewards.offer(state, reward)
  if not rewards.claimable or reward ~= "campaign" or state.offered[reward] or state.modal or state[reward] ~= 1 then return end
  state.offered[reward], state.modal = true, { reward = reward }
end
function rewards.card(state) return state.modal end
function rewards.close(state) state.modal = nil end
local function positiveInteger(value)
  return type(value) == "number" and value > 0 and value <= 9007199254740991 and value == math.floor(value)
end
local function amount(units)
  local value = string.format("%.6f", units / 1000000)
  value = string.gsub(value, "0+$", "")
  return string.gsub(value, "%.$", "")
end
function rewards.pump(state, now)
  if now >= state.refreshAt then rewards.sync(state, now); state.refreshAt = now + 1 end
  if now < state.nextAt then return end
  if state.claiming then
    local reward = state.claiming
    local answer = decode(state.host.dew("claim-status")) or {}
    if answer.status == "pending" then state.nextAt = now + 0.5; return end
    state.claiming = nil
    local card = state.modal and state.modal.reward == reward and state.modal
    if answer.status ~= "done" or answer.reward ~= names[reward] or
      (answer.owner ~= nil and answer.owner ~= state.claimOwner) or
      type(answer.credited) ~= "boolean" or (answer.credited and not positiveInteger(answer.units)) then
      if card then card.failed, card.ineligible = true, answer.status == "ineligible" end
      state.nextAt = now + 60
      return
    end
    state[reward] = 2
    save(state, now)
    if answer.credited then
      state.modal = { reward = reward, amount = amount(answer.units) }
    elseif card then card.empty, card.signin, card.amount, card.failed = true, false, nil, false end
    state.nextAt = now
    return
  end
  if not rewards.claimable then return end
  for _, reward in ipairs(order) do
    if state[reward] == 1 and (reward ~= "campaign" or state.asked[reward]) then
      local answer = decode(state.host.dew("claim:" .. names[reward])) or {}
      local card = state.modal and state.modal.reward == reward and state.modal
      if answer.status == "pending" then
        state.claiming, state.claimOwner, state.nextAt = reward, state.owner, now + 0.5
        if card then card.signin, card.failed, card.ineligible = false, false, false end
      elseif answer.status == "signin" then
        if state.fresh[reward] then state.modal = { reward = reward, signin = true } end
        state.fresh[reward], state.nextAt = false, now + 5
      elseif answer.status == "busy" then state.nextAt = now + 1
      else
        if card then card.failed, card.ineligible = true, answer.status == "ineligible" end
        state.nextAt = now + 60
      end
      return
    end
  end
end
return rewards
