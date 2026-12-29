local bits = require("./pending_marks")
local account = require("../profile/account")
local storage = require("./storage")
local coins = { AMOUNT = 15 }
local slots = 333

local function record(owner)
  if owner == nil then owner = account.owner() end
  if owner == "" then return "completion.coins.v1.guest" end
  if type(owner) == "string" and #owner == 64 and not string.find(owner, "[^0-9a-f]") then
    return "completion.coins.v1." .. owner
  end
end

local function read(name)
  local marks, missing = storage.read(name)
  if missing then
    return string.rep("0", slots)
  end
  if marks and #marks == slots and not string.find(marks, "[^01]") then
    return marks
  end
end

-- One owner's marks, for joining the same wallet across devices and identities.
function coins.marks(owner)
  return read(record(owner))
end

function coins.write(owner, marks)
  if type(marks) ~= "string" or #marks ~= slots or string.find(marks, "[^01]") then return false end
  return (storage.write(record(owner), marks))
end

function coins.clear(owner)
  local name = record(owner)
  local _, missing = storage.read(name)
  return missing or storage.restore(name, nil)
end

function coins.total(owner)
  local marks = read(record(owner))
  if not marks then
    return 0
  end
  local _, count = string.gsub(marks, "1", "")
  return count * coins.AMOUNT
end

function coins.defer(level, owner)
  if owner == nil then return false end
  local name = record(owner)
  if not name or level < 1 or level > 999 or level % 3 ~= 0 then return false end
  return bits.defer(name, slots, level / 3)
end

local function recoverMarks(owner, extra)
  local name = record(owner)
  local marks = read(name)
  if not marks then return false end
  local all = bits.combine(marks, extra)
  if all == marks then return true, false end
  return storage.write(name, all), true
end

function coins.recover(owner)
  if owner == nil then return false end
  local name = record(owner)
  if not name then return false end
  return bits.recover(name, slots, recoverMarks, owner)
end

function coins.award(level, owner)
  if level < 1 or level > 999 or level % 3 ~= 0 then
    return 0
  end
  local name = record(owner)
  local marks = read(name)
  if not marks then
    return nil
  end
  local slot = level / 3
  if string.sub(marks, slot, slot) == "1" then
    return 0
  end
  local updated = string.sub(marks, 1, slot - 1) .. "1" .. string.sub(marks, slot + 1)
  if storage.write(name, updated) then
    return coins.AMOUNT
  end
end

return coins
