local account = require("../profile/account")
local storage = require("./storage")
local chest = {
  prizes = { 20, 25, 30, 35, 40, 50, 100 },
  hints = { 0, 1, 0, 1, 0, 0, 1 },
  skins = { 8, 9 },
}

local function record(owner)
  if owner == "" then return "earned.shovey.daily-chest.guest.v1" end
  if type(owner) == "string" and #owner == 64 and not string.find(owner, "[^0-9a-f]") then
    return "earned.shovey.daily-chest.account." .. owner .. ".v1"
  end
end

local function littleEndian(bytes, offset, length)
  local value = 0
  for index = 0, length - 1 do
    value = value + bytes[offset + index] * 256 ^ index
  end
  return value
end

local function hex(value, length)
  local bytes = {}
  for index = 1, length do
    bytes[index] = string.format("%02x", value % 256)
    value = math.floor(value / 256)
  end
  return table.concat(bytes)
end

-- Keep the old aggregate separate. Only those coins earned one hint per
-- hundred. Each new claim records its UTC date and prize slot in the same
-- write, so the wallet, wardrobe and streak always describe the same save.
local function decode(data)
  local old = string.sub(data, 1, 3) == "c1:"
  if (old and #data ~= 27) or #data < 27 or (#data - 27) % 7 ~= 0 or
      not string.match(data, "^c[12]:[0-9a-f]+$") then return nil end
  local bytes = {}
  for index = 1, 12 do
    bytes[index] = tonumber(string.sub(data, 2 * index + 2, 2 * index + 3), 16)
  end
  local days = littleEndian(bytes, 2, 2)
  local last = littleEndian(bytes, 4, 4)
  if last == 4294967295 then last = -1 end
  local week, coins = bytes[8], littleEndian(bytes, 9, 4)
  if bytes[1] ~= 1 or week > 7 or coins < days * 20 or coins > days * 100 or
    (days == 0 and (last ~= -1 or week ~= 0)) or (days > 0 and (last < 0 or last > 4000000 or week == 0)) then
    return nil
  end
  local plan = { days = days, last = last, week = week, coins = coins, hints = math.floor(coins / 100),
    legacy = { days = days, last = last, week = week, coins = coins }, logins = {}, cycles = 0 }
  local previous = -1
  for at = 28, #data, 7 do
    local day = tonumber(string.sub(data, at, at + 5), 16)
    local slot = tonumber(string.sub(data, at + 6, at + 6))
    if day <= previous or day > 4000000 or day == last or not chest.prizes[slot] then return nil end
    previous, plan.logins[day] = day, slot
    plan.days = plan.days + 1
    plan.coins = plan.coins + chest.prizes[slot]
    plan.hints = plan.hints + chest.hints[slot]
    if slot == 7 then plan.cycles = plan.cycles + 1 end
    if day > plan.last then plan.last, plan.week = day, slot end
  end
  return plan
end

-- The title and shop poll the wallet every frame. Reuse only an identical,
-- successfully read record, never a prior value when storage is unavailable.
local cachedData, cachedPlan
local function read(name)
  local data, missing = storage.read(name)
  if missing then data = "c1:010000ffffffff0000000000" end
  if not data then return nil end
  if data ~= cachedData then cachedData, cachedPlan = data, decode(data) end
  return cachedPlan
end

function chest.encode(plan)
  local base = plan.legacy or plan
  local entries = {}
  for day, slot in pairs(plan.logins or {}) do
    entries[#entries + 1] = string.format("%06x%d", day, slot)
  end
  table.sort(entries)
  return "c2:01" .. hex(base.days, 2) .. hex(base.last < 0 and 4294967295 or base.last, 4) ..
    hex(base.week, 1) .. hex(base.coins, 4) .. table.concat(entries)
end

function chest.load()
  return read(record(account.owner()))
end

-- One owner's plan, for joining the same wallet across devices and identities.
function chest.read(owner)
  return read(record(owner))
end

function chest.write(owner, plan)
  return (storage.write(record(owner), chest.encode(plan)))
end

function chest.clear(owner)
  local name = record(owner)
  local _, missing = storage.read(name)
  return missing or storage.restore(name, nil)
end

function chest.today(now)
  return math.floor((now or os.time()) / 86400)
end

function chest.ready(plan, today)
  return plan and today >= 0 and today <= 4000000 and today % 1 == 0 and today > plan.last and plan.days < 65535
end

function chest.day(plan, today)
  if not plan then
    return 1
  elseif today == plan.last then
    return math.max(1, plan.week)
  elseif today == plan.last + 1 then
    return plan.week % 7 + 1
  end
  return 1
end

function chest.skin(plan, collected)
  if not plan then return nil end
  if collected and plan.week == 7 then
    if plan.logins[plan.last] == 7 then return chest.skins[plan.cycles] end
    return nil
  end
  return chest.skins[plan.cycles + 1]
end

function chest.claim(today, expectedSlot)
  -- The previous wallet may already contain today’s claim.
  if account.replaced() then return false end
  local name = record(account.owner())
  local plan = read(name)
  if not chest.ready(plan, today) then
    return false
  end
  local week = chest.day(plan, today)
  if expectedSlot and expectedSlot ~= week then return false end
  return (storage.write(name, chest.encode(plan) .. string.format("%06x%d", today, week)))
end

function chest.availableAfter()
  local plan = chest.load()
  return plan and (plan.last + 1) * 86400000 or -1
end

return chest
