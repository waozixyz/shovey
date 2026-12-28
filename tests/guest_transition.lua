local account = require("../game/profile/account")
local joined = require("../game/profile/joined_account")
local storage = require("../game/shop/storage")
local first, other = string.rep("a", 64), string.rep("b", 64)
local status, adopted, missing
account.install({ records = function() return status end })
storage.read = function(name)
  assert(name == "earned.shovey.guest-adopted.v1")
  return adopted, missing
end
local function bind(owner, temporary, previous)
  status = '{"status":"done","game_progress":"account-v1","account":"' .. owner ..
    '","temporary":' .. tostring(temporary) .. ',"join":"' .. (previous or "") .. '"}'
  account.pump()
end
bind(first, true)
missing = true
assert(joined.continuesGuest(""))
assert(not joined.continuesGuest(other))
missing = false
assert(not joined.continuesGuest(""))
adopted = first
assert(joined.continuesGuest(""))
bind(other, true)
assert(not joined.continuesGuest(""))
adopted, missing = nil, true
bind(other, false)
assert(not joined.continuesGuest(""))
bind(other, true, first)
assert(not joined.continuesGuest(""))
print("Guest transition preserves the first local profile only, including retries and unreadable storage")
