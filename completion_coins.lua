local coins = { AMOUNT = 15 }
local name = "completion.coins.v1.guest"
local slots = 333

local function read()
  local marks = love.filesystem.read(name)
  if not marks then
    return string.rep("0", slots)
  end
  if #marks == slots and not string.find(marks, "[^01]") then
    return marks
  end
end

function coins.total()
  local marks = read()
  if not marks then
    return 0
  end
  local _, count = string.gsub(marks, "1", "")
  return count * coins.AMOUNT
end

function coins.award(level)
  if level < 1 or level > 999 or level % 3 ~= 0 then
    return 0
  end
  local marks = read()
  if not marks then
    return nil
  end
  local slot = level / 3
  if string.sub(marks, slot, slot) == "1" then
    return 0
  end
  local updated = string.sub(marks, 1, slot - 1) .. "1" .. string.sub(marks, slot + 1)
  if love.filesystem.write(name, updated) then
    return coins.AMOUNT
  end
end

return coins
