local account = require("../game/profile/account")
local joined = require("../game/profile/joined_account")
local storage = require("../game/shop/storage")
local first, other = string.rep("a", 64), string.rep("b", 64)
local status, adopted, missing
account.install({ records = function() return status end })
local read = storage.read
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

local store = require("./shop_storage_fixture").new()
local records = require("../game/shop/coin_records")
local chest = require("../game/shop/daily_chest")
local coins = require("../game/shop/completion_coins")
-- Restore the real storage adapter for a synthetic disk.
storage.read = read
local state = records.new({})
state.at = 1
bind("", false)
assert(chest.claim(20000) and coins.award(3, "") == 15)
store.owner = first
bind(first, true)
store.writable = false
assert(not records.pump(state, 0.1, false) and not state.taken)
store.writable = true
assert(records.pump(state, 0.2, false) and state.taken == first)
assert(chest.claim(20001) and chest.load().coins == 45 and coins.total(first) == 15)
assert(storage.write(records.guestMarker, first))
store:reload()
store.owner = ""
assert(chest.claim(20002) and coins.award(6, "") == 15)
store.owner = other
bind(other, true)
assert(not records.pump(state, 0.3, false))
assert(chest.load().days == 0 and coins.total(other) == 0 and coins.total("") == 15)
print("Guest wallet adopted before next poll, with retry and later profile isolation")
