-- One bit per earned level. Keep it in memory if even the retry file is refused.
local storage = require("./storage")
local bits = {}
local unsaved = {}
function bits.combine(marks, extra)
  if not extra then return marks end
  for slot in extra:gmatch("()1") do
    if marks:sub(slot, slot) ~= "1" then marks = marks:sub(1, slot - 1) .. "1" .. marks:sub(slot + 1) end
  end
  return marks
end

local function pending(name, slots)
  local marks, missing = storage.read(name .. ".pending")
  if missing then return unsaved[name], true, true end
  if not marks or #marks ~= slots or marks:find("[^01]") then return nil, false end
  return bits.combine(marks, unsaved[name]), true
end

function bits.defer(name, slots, slot)
  local marks = unsaved[name] or string.rep("0", slots)
  unsaved[name] = marks:sub(1, slot - 1) .. "1" .. marks:sub(slot + 1)
  local all = pending(name, slots)
  if not all or not storage.write(name .. ".pending", all) then return false end
  unsaved[name] = nil
  return true
end

-- Apply the union before removing the retry file. Interrupted cleanup must
-- finish before transferring a guest wallet, even if the union was unchanged.
function bits.recover(name, slots, apply, owner)
  local extra, readable, missing = pending(name, slots)
  if not extra then return readable, false end
  local durable, changed = apply(owner, extra)
  if not durable then
    if unsaved[name] and storage.write(name .. ".pending", extra) then unsaved[name] = nil end
    return false
  end
  unsaved[name] = nil
  return missing or storage.restore(name .. ".pending", nil), changed
end

return bits
