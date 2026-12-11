local account = require("../game/profile/account")
local chest = require("../game/shop/daily_chest")
local json = require("../game/puzzle/json")
local locales = require("../game/i18n/locales")
local reminder = require("../game/shop/chest_reminder")

local files = { language = "en" }
love = { filesystem = {
  read = function(name) return files[name] end,
  isMissing = function(name) return files[name] == nil end,
  isReady = function() return true end,
  write = function(name, data) files[name] = data; return true end,
  flush = function() return true end,
} }
locales.load()
local owner = ""
account.install({ records = function()
  return owner and '{"status":"done","game_progress":"account-v1","account":"' .. owner .. '"}' or '{}'
end })
account.pump()

local function policy(enabled, time, expected, hours, minutes)
  local on, hour, minute = reminder.policy(enabled, time)
  assert(on == expected and hour == hours and minute == minutes)
end
policy(nil, nil, true, 19, 0)
policy("off", "20:15", false, 20, 15)
policy("", "bad", true, 19, 0)
policy("on", "24:99", true, 19, 0)
policy("on", "19:-1", true, 19, 0)
policy("on", "00:00", true, 0, 0)

local calls, permission, failSchedule = {}, false, false
local function host(raw)
  local request = json.decode(raw)
  calls[#calls + 1] = request
  if request.id then assert(request.id == "hosted:arcade.shovey:shovey.daily-chest") end
  local responses = {
    ["daily-status"] = permission and "ready" or "unavailable",
    ["daily-authorize"] = "requested", ["daily-opened"] = "opened", ["daily-cancel"] = "cancelled",
    daily = permission and not failSchedule and "scheduled" or "unavailable",
  }
  return '{"state":"' .. responses[request.op] .. '"}'
end

local state = reminder.new(host)
assert(reminder.active(state, true, "title") and reminder.active(state, true, "play"))
assert(not reminder.active(state, false, "play") and not reminder.active(state, true, "profile"))
assert(not reminder.active(state, true, "island") and not reminder.active(nil, true, "title"))
assert(not reminder.active(reminder.new(nil), true, "title"))
reminder.pump(reminder.new(nil), 100)
reminder.pump(state, 100)
assert(calls[1].op == "daily-status" and calls[2].op == "daily-authorize" and calls[4].op == "daily-opened")
assert(calls[3].op == "daily" and calls[3].hour == 19 and calls[3].minute == 0 and calls[3].availableAfter == 0)
assert(calls[3].opened and calls[3].suppressOnOpen and calls[3].suppressWhenFocused and #calls[3].text > 0)
assert(state.configured == nil and files["chest.reminder.permission"] == "asked")
reminder.pump(state, 100)
assert(#calls == 4)
permission = true
reminder.pump(state, 101)
assert(#calls == 6 and calls[5].op == "daily" and state.configured)
reminder.pump(state, 102)
assert(#calls == 7 and calls[7].op == "daily-opened")

assert(chest.claim(100))
reminder.pump(state, 103)
assert(calls[8].op == "daily" and calls[8].availableAfter == 101 * 86400000 and calls[8].opened)
state = reminder.new(host)
reminder.pump(state, 104)
assert(calls[10].op == "daily-status" and calls[11].op == "daily" and calls[11].id == calls[8].id)

files["chest.reminder.enabled"] = "off"
reminder.pump(state, 105)
reminder.pump(state, 106)
assert(#calls == 13 and calls[13].op == "daily-cancel" and not state.configured)
files["chest.reminder.enabled"], files["chest.reminder.time"] = "on", "20:15"
reminder.pump(state, 107)
assert(calls[14].hour == 20 and calls[14].minute == 15 and state.configured)
owner = nil
account.pump()
reminder.pump(state, 108)
assert(#calls == 16 and calls[16].op == "daily-cancel" and not state.configured)
owner, failSchedule = "", true
account.pump()
reminder.pump(state, 109)
assert(not state.configured and calls[17].op == "daily")
failSchedule = false
reminder.pump(state, 110)
assert(state.configured and calls[19].op == "daily" and calls[20].op == "daily-opened")
print("Chest reminder policy, foreground scope, claim cutoff, retry and cancellation passed")
os.exit(0)
