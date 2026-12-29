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

-- A failed award must not hold the campaign checkpoint or the next board.
-- Keep one bit per earned level, including in memory during a full outage.
local unsaved = {}
local function combine(marks, extra)
  if not extra then return marks end
  for slot in extra:gmatch("()1") do
    if marks:sub(slot, slot) ~= "1" then marks = marks:sub(1, slot - 1) .. "1" .. marks:sub(slot + 1) end
  end
  return marks
end

local function pending(name)
  local marks, missing = storage.read(name .. ".pending")
  if missing then return unsaved[name], true, true end
  if not marks or #marks ~= slots or marks:find("[^01]") then return nil, false end
  return combine(marks, unsaved[name]), true
end

function coins.defer(level, owner)
  if owner == nil then return false end
  local name = record(owner)
  if not name or level < 1 or level > 999 or level % 3 ~= 0 then return false end
  local slot = level / 3
  local marks = unsaved[name] or string.rep("0", slots)
  unsaved[name] = marks:sub(1, slot - 1) .. "1" .. marks:sub(slot + 1)
  local all = pending(name)
  if not all or not storage.write(name .. ".pending", all) then return false end
  unsaved[name] = nil
  return true
end

-- Flush the union first. Interrupted cleanup is safe to repeat, and must
-- finish before transferring the guest wallet to a different identity.
function coins.recover(owner)
  if owner == nil then return false end
  local name = record(owner)
  if not name then return false end
  local extra, readable, missing = pending(name)
  if not extra then return readable, false end
  local marks = read(name)
  if not marks then return false end
  local all = combine(marks, extra)
  if all ~= marks and not storage.write(name, all) then
    if unsaved[name] and storage.write(name .. ".pending", extra) then unsaved[name] = nil end
    return false
  end
  unsaved[name] = nil
  return missing or storage.restore(name .. ".pending", nil), all ~= marks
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
