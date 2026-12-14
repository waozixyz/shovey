local store = require("./shop_storage_fixture").new()
local chest = require("../game/shop/daily_chest")
local reminder = require("../game/shop/chest_reminder")
local json = require("../game/puzzle/json")
local locales = require("../game/i18n/locales")
local guest = "earned.shovey.daily-chest.guest.v1"
locales.load()

local function check(day, slot, granted, coins)
  local plan = assert(chest.load())
  assert(plan.coins == coins and chest.day(plan, day) == slot)
  assert((day == plan.last and plan.week or 0) == granted)
  return plan
end

assert(chest.ready(check(100, 1, 0, 0), 100) and chest.availableAfter() == 0)
assert(not chest.claim(-1) and not chest.claim(4000001))
assert(chest.claim(100))
check(100, 1, 1, 20)
assert(chest.availableAfter() == 101 * 86400000)
local writes = store.writes
assert(not chest.ready(chest.load(), 100) and not chest.claim(100) and not chest.claim(99) and store.writes == writes)
store:reload()
check(101, 2, 0, 20)
assert(chest.claim(101))
check(101, 2, 2, 45)
check(103, 1, 0, 45)
assert(chest.claim(103))
check(103, 1, 1, 65)
for index, total in ipairs({ 90, 120, 155, 195, 245, 345 }) do
  local day = 103 + index
  local before = chest.load()
  assert(chest.day(before, day) == index + 1 and chest.claim(day))
  assert(chest.load().hints == before.hints + chest.hints[index + 1])
  check(day, index + 1, index + 1, total)
end
check(110, 1, 0, 345)
store:reload()
assert(not chest.claim(109) and chest.claim(110))
check(110, 1, 1, 365)
store.writable = false
assert(not chest.claim(111))
check(110, 1, 1, 365)
store.writable = true
store:reload()
assert(chest.claim(111) and not chest.claim(111))
check(111, 2, 2, 390)
store.flushable = false
assert(not chest.claim(112) and chest.load() == nil and chest.availableAfter() == -1)
assert(store.durable[guest] ~= store.staged[guest])
store.flushable = true
check(112, 3, 3, 420)
assert(not chest.claim(112) and store.durable[guest] == store.staged[guest])

for _, owner in ipairs({ store.a, store.b }) do
  store.owner = owner
  check(112, 1, 0, 0)
  assert(chest.claim(112))
  check(112, 1, 1, 20)
end
store.owner = ""
check(112, 3, 3, 420)
assert(not chest.claim(112))
for _, owner in ipairs({ "guest", "invalid" }) do
  store.owner = owner
  assert(chest.load() == nil and not chest.claim(113) and chest.availableAfter() == -1)
end
store.owner = nil
assert(chest.load() == nil and not chest.claim(113))
store.owner = store.a
assert(chest.claim(113))
store.ready = false
assert(chest.load() == nil and not chest.claim(114) and chest.availableAfter() == -1)
store.ready = true
check(114, 3, 0, 45)
assert(chest.claim(114))
check(114, 3, 3, 75)
local record = "earned.shovey.daily-chest.account." .. store.a .. ".v1"
store.staged[record] = "c1:bad"
writes = store.writes
assert(chest.load() == nil and not chest.claim(115) and chest.availableAfter() == -1 and store.writes == writes)
store:reload()

local function policy(enabled, time, expected, hour, minute)
  local on, h, m = reminder.policy(enabled, time)
  assert(on == expected and h == hour and m == minute)
end
policy(nil, nil, true, 19, 0)
policy("off", "20:15", false, 20, 15)
policy("on", "24:99", true, 19, 0)
policy("", "bad", true, 19, 0)

local calls, refuse, permission = {}, false, "unavailable"
local function provider(data)
  local request = json.decode(data)
  local op = request.op
  if op ~= "daily-status" and op ~= "daily-authorize" then
    assert(request.id == "hosted:arcade.shovey:shovey.daily-chest")
  end
  calls[#calls + 1] = request
  if op == "daily-status" then return '{"state":"' .. permission .. '"}' end
  if op == "daily" then return refuse and '{"state":"failed"}' or '{"state":"scheduled"}' end
  if op == "daily-cancel" then return '{"state":"cancelled"}' end
  return '{"state":"done"}'
end
local state = reminder.new(provider)
assert(reminder.active(state, true, "title") and not reminder.active(state, false, "title"))
assert(not reminder.active(state, true, "profile") and not reminder.active(state, true, "island"))
assert(not reminder.active(reminder.new(), true, "play"))
reminder.pump(state, 1)
assert(#calls == 4 and calls[1].op == "daily-status" and calls[2].op == "daily-authorize")
local spec = calls[3]
assert(spec.op == "daily" and spec.hour == 19 and spec.minute == 0 and spec.availableAfter == 115 * 86400000)
assert(spec.suppressOnOpen and spec.suppressWhenFocused and spec.opened and spec.title == locales.text("shovey_shop_chest"))
assert(spec.text == locales.text("shovey_chest_reminder") and calls[4].op == "daily-opened")
assert(store.durable["chest.reminder.permission"] == "asked")
reminder.pump(state, 1)
reminder.pump(state, 2)
assert(#calls == 5 and calls[5].op == "daily-opened")
assert(chest.claim(115))
reminder.pump(state, 3)
assert(calls[6].op == "daily" and calls[6].availableAfter == 116 * 86400000)

state = reminder.new(provider)
reminder.pump(state, 4)
assert(calls[8].op == "daily-status" and calls[9].op == "daily" and calls[10].op == "daily-opened")
store.staged["chest.reminder.enabled"] = "off"
reminder.pump(state, 5)
reminder.pump(state, 6)
assert(#calls == 11 and calls[11].op == "daily-cancel")
store.staged["chest.reminder.enabled"], store.staged["chest.reminder.time"] = "on", "20:15"
refuse = true
reminder.pump(state, 7)
assert(not state.configured and calls[12].hour == 20 and calls[12].minute == 15)
refuse = false
reminder.pump(state, 8)
assert(state.configured and calls[14].op == "daily")
store.staged[record] = "corrupt"
reminder.pump(state, 9)
assert(not state.configured and calls[16].op == "daily-cancel")

-- A c1 account keeps its earned coins and implicit hints, even when the
-- first new claim is a hint day. The old day cannot be taken a second time.
store.staged[record] = "c1:0106006400000006c8000000"
local old = check(100, 6, 6, 200)
assert(old.hints == 2 and old.cycles == 0 and not chest.claim(100))
assert(not chest.claim(101, 1) and chest.claim(101, 7))
store:reload()
local first = check(101, 7, 7, 300)
assert(first.cycles == 1 and first.hints == 3 and chest.skin(first, true) == 8 and chest.skin(first, false) == 9)
assert(not chest.claim(101) and string.sub(store.staged[record], 1, 3) == "c2:")
for day = 102, 108 do assert(chest.claim(day)) end
local second = check(108, 7, 7, 600)
assert(second.cycles == 2 and second.hints == 6 and chest.skin(second, true) == 9 and not chest.skin(second, false))
store.staged[record] = store.staged[record] .. "00006c7"
assert(not chest.load() and not chest.claim(109))
store:reload()
assert(not chest.claim(108) and chest.load().hints == 6)

print("Log-in missions: migrated claims, two exclusive skins, seven UTC rewards, missed day, wrap, pending flush, owner isolation, and scoped reminder scheduling and retries passed")
os.exit(0)
