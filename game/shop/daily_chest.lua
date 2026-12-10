local chest = { prizes = { 20, 25, 30, 35, 40, 50, 100 } }
local record = "earned.shovey.daily-chest.guest.v1"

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

function chest.load()
  local data = love.filesystem.read(record)
  if not data and not love.filesystem.getInfo(record) then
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

function chest.today()
  return math.floor(os.time() / 86400)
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
  local plan = chest.load()
  if not chest.ready(plan, today) then
    return false
  end
  local week = chest.day(plan, today)
  local coins = plan.coins + chest.prizes[week]
  return love.filesystem.write(record, "c1:01" .. hex(plan.days + 1, 2) .. hex(today, 4) .. hex(week, 1) .. hex(coins, 4))
end

return chest
