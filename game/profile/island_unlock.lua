local json = require("../puzzle/json")
local grants = require("waozi/grants/grants")
local unlock = { APP = "arcade.shovey-island" }

function unlock.new()
  return { owner = "", owned = false, remembered = false, connected = false, saved = false,
    stage = "idle", retryAt = 0, price = 0, regular = 0, percent = 0, wanted = 0, noticeUntil = 0 }
end

-- An account id, as the shared Grants checks read it.
function unlock.ownerValid(owner)
  return type(owner) == "string" and grants.ownerValid(owner)
end

function unlock.refresh(state)
  if state.wanted == 0 and (state.stage == "idle" or state.stage == "ready") then
    state.stage, state.retryAt = "idle", 0
  end
end

function unlock.busy(state)
  return state.stage == "confirm-needed" or state.stage == "confirming"
end

local function say(state, notice, now)
  state.notice, state.noticeUntil = notice, now + 5
end

local function drop(state, notice, now)
  if state.wanted == 0 then return end
  state.wanted = 0
  say(state, notice, now)
end

function unlock.shown(state)
  if state.price > 0 then
    return state.price, state.regular > 0 and state.regular or state.price, state.percent
  end
  return 51000000, 85000000, 40
end

function unlock.buy(state)
  if state.owned or state.stage ~= "ready" or state.price <= 0 then return false end
  state.request = "shovey.island:" .. string.format("%.0f", state.price)
  state.notice, state.stage = nil, "confirm-needed"
  return true
end

local function confirm(state, now)
  if state.wanted <= 0 or state.stage ~= "ready" then return end
  if state.wanted ~= state.price then
    drop(state, "shovey_island_changed", now)
    return
  end
  unlock.buy(state)
end

function unlock.press(state, now)
  if state.owned or state.wanted ~= 0 or unlock.busy(state) then return end
  state.notice = nil
  if state.remembered then
    state.wanted = -1
  elseif not state.connected then
    state.action = "signin"
  else
    state.wanted = unlock.shown(state)
    if state.stage == "ready" then confirm(state, now) end
    if state.stage == "idle" then state.retryAt = 0 end
  end
end

function unlock.takeAction(state)
  local action = state.action
  state.action = nil
  return action
end

function unlock.next(state, now)
  if state.owned then return "" end
  if state.stage == "idle" and now >= state.retryAt then
    state.stage = "syncing"
    return "refresh"
  elseif state.stage == "quote-needed" then
    state.stage = "quoting"
    return "shovey.island.quote"
  elseif state.stage == "confirm-needed" then
    state.stage = "confirming"
    return state.request
  end
  return ""
end

local function units(value)
  if type(value) == "number" and value > 0 and value <= 1000000000000 and value == math.floor(value) then return value end
  return 0
end

function unlock.answer(state, text, now)
  local ok, answer = pcall(json.decode, text)
  if not ok or type(answer) ~= "table" or type(answer.owner) ~= "string" then return false end
  local owner = unlock.ownerValid(answer.owner) and answer.owner or ""
  local changed = owner ~= state.owner
  if changed then
    for key in pairs(state) do state[key] = nil end
    for key, value in pairs(unlock.new()) do state[key] = value end
    state.owner = owner
  end
  state.connected = answer.connected == true and owner ~= ""
  if answer.island_owned == true and owner ~= "" then
    state.owned, state.stage, state.notice, state.wanted = true, "idle", nil, 0
    return changed
  end
  if state.owned or answer.status == "pending" then return changed end

  if state.stage == "syncing" then
    if not state.connected then
      state.stage, state.retryAt, state.remembered = "idle", now + 5, false
      drop(state, "shovey_island_signin", now)
    elseif answer.status == "failed" then
      state.stage, state.retryAt = "idle", now + 30
      drop(state, "shovey_island_offline", now)
    else
      state.remembered = false
      if state.wanted < 0 then state.wanted = 0 end
      state.stage = "quote-needed"
    end
  elseif state.stage == "quoting" then
    local price = units(answer.island_price_units)
    if price > 0 then
      local percent = answer.island_discount_percent
      state.price, state.regular = price, units(answer.island_regular_price_units)
      state.percent = type(percent) == "number" and percent > 0 and percent < 100 and math.floor(percent) or 0
      state.stage = "ready"
      confirm(state, now)
    else
      state.stage, state.retryAt = "idle", now + (state.connected and 30 or 5)
      drop(state, state.connected and "shovey_island_offline" or "shovey_island_signin", now)
    end
  elseif state.stage == "confirming" then
    state.wanted = 0
    if answer.status == "price_changed" then
      state.price, state.stage = 0, "quote-needed"
      say(state, "shovey_island_changed", now)
    else
      state.stage = "ready"
      if answer.status == "insufficient" then
        say(state, "shovey_island_insufficient", now)
        state.action = "dew"
      elseif answer.status == "signin" then
        say(state, "shovey_island_signin", now)
        state.action = "signin"
      else
        say(state, "shovey_island_failed", now)
      end
    end
  end
  return changed
end

function unlock.recordName(state)
  return unlock.ownerValid(state.owner) and "island.v1." .. state.owner or ""
end

function unlock.record(state)
  if not state.owned or unlock.recordName(state) == "" then return "" end
  return '{"version":1,"owner":"' .. state.owner .. '","owned":true}'
end

function unlock.restore(state, record)
  if unlock.recordName(state) == "" then return false end
  local ok, saved = pcall(json.decode, record)
  if not ok or type(saved) ~= "table" or saved.version ~= 1 or saved.owner ~= state.owner or saved.owned ~= true then return false end
  -- A saved record can show ownership while the host checks authorization.
  state.owned, state.saved, state.remembered, state.stage = true, true, true, "idle"
  return true
end

local function amount(units)
  return string.gsub(string.gsub(string.format("%.6f", units / 1000000), "0+$", ""), "%.$", "") .. " Dew"
end

function unlock.label(state, text)
  if state.wanted < 0 then return text("shovey_island_opening") end
  if state.wanted > 0 or unlock.busy(state) then return text("shovey_island_unlocking") end
  return text("shovey_island_unlock") .. " · " .. amount(unlock.shown(state))
end

function unlock.offer(state)
  local price, regular, percent = unlock.shown(state)
  return not state.owned and not state.remembered and state.wanted == 0 and not unlock.busy(state) and percent > 0 and regular > price
end

function unlock.caption(state, text)
  if state.owned then return "" end
  local price, regular, percent = unlock.shown(state)
  return amount(price) .. ((percent > 0 and regular > price) and " · " .. text("shovey_island_off") or "")
end

function unlock.notice(state, now, text)
  return not state.owned and state.notice and now < state.noticeUntil and text(state.notice) or ""
end

return unlock
