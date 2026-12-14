local account = require("../profile/account")
local storage = require("./storage")
local chest = { prizes = { 20, 25, 30, 35, 40, 50, 100 } }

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

local function read(name)
  local data, missing = storage.read(name)
  if missing then
    return { days = 0, last = -1, week = 0, coins = 0 }
  end
  if not data or #data ~= 27 or not string.match(data, "^c1:[0-9a-f]+$") then
    return nil
  end
  local bytes = {}
  for index = 1, 12 do
    bytes[index] = tonumber(string.sub(data, 2 * index + 2, 2 * index + 3), 16)
  end
  local days = littleEndian(bytes, 2, 2)
  local last = littleEndian(bytes, 4, 4)
  if last == 4294967295 then
    last = -1
  end
  local week, coins = bytes[8], littleEndian(bytes, 9, 4)
  if bytes[1] ~= 1 or week > 7 or coins < days * 20 or coins > days * 100 or
    (days == 0 and (last ~= -1 or week ~= 0)) or (days > 0 and (last < 0 or last > 4000000 or week == 0)) then
    return nil
  end
  return { days = days, last = last, week = week, coins = coins }
end

local function encode(plan)
  return "c1:01" .. hex(plan.days, 2) .. hex(plan.last < 0 and 4294967295 or plan.last, 4) ..
    hex(plan.week, 1) .. hex(plan.coins, 4)
end

function chest.load()
  return read(record(account.owner()))
end

-- One owner's plan, for joining the same wallet across devices and identities.
function chest.read(owner)
  return read(record(owner))
end

function chest.write(owner, plan)
  return (storage.write(record(owner), encode(plan)))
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
  return plan and today >= 0 and today <= 4000000 and today > plan.last and plan.days < 65535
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

function chest.claim(today)
  local name = record(account.owner())
  local plan = read(name)
  if not chest.ready(plan, today) then
    return false
  end
  local week = chest.day(plan, today)
  local claimed = { days = plan.days + 1, last = today, week = week, coins = plan.coins + chest.prizes[week] }
  local durable = storage.write(name, encode(claimed))
  return durable
end

function chest.availableAfter()
  local plan = chest.load()
  return plan and (plan.last + 1) * 86400000 or -1
end

return chest
