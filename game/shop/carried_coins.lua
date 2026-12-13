local storage = require("./storage")
local carried = {}

local function record(owner)
  if type(owner) == "string" and #owner == 64 and not string.find(owner, "[^0-9a-f]") then
    return "coins.carried.v1." .. owner
  end
end

-- Coins an account keeps from a guest wallet that joined it. Guests have none.
function carried.total(owner)
  if owner == "" then return 0 end
  local data, missing = storage.read(record(owner))
  if missing then return 0 end
  local amount = data and string.match(data, "^%d+$") and tonumber(data)
  if amount and amount <= 1000000000 and amount % 5 == 0 then return amount end
end

function carried.write(owner, amount)
  return (storage.write(record(owner), string.format("%d", amount)))
end

return carried
