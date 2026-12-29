local account = require("../game/profile/account")
local owner, enabled, attempts, polls, writable = "", false, 0, 0, false
local first = string.rep("a", 64)
local function status()
  return '{"status":"done","game_progress":"account-v1","account":"' .. owner ..
    '","temporary":' .. tostring(owner == first) .. '}'
end
account.install({ records = status,
  temporaryAccounts = function(value) enabled = value end,
  pumpAccounts = function()
    polls = polls + 1
    if enabled and owner == "" then
      attempts = attempts + 1
      if writable then owner = first end
    end
  end })
local session = { owner = "", durable = true, dirty = true }
local view = { now = 0, page = "title", progressSession = session }
assert(account.pump() and attempts == 0)
local function frames(start, count)
  for i = start, start + count - 1 do
    view.now = i / 60
    account.background(view, false)
  end
end
frames(0, 600)
assert(attempts == 0 and polls == 11, "guest-only build should poll once per second")
view.page, view.game, view.completionPath = "play", { won = true }, { submitted = true }
frames(600, 120)
assert(polls == 13, "idle guest result polls: " .. tostring(polls - 11))
view.checkpointPending = true
frames(720, 5)
assert(polls == 18, "a pending checkpoint must wake the result screen")
view.checkpointPending = false
view.allowTemporary = true
view.page = "levels"
frames(725, 1800)
assert(attempts == 1 and not enabled and polls <= 68)
local idlePolls = polls - 18
view.page, view.now = "play", 43
account.background(view, true)
assert(attempts == 1)
writable, view.page = true, "title"
assert(account.background(view, false) and account.owner() == first and attempts == 2)
local before = polls
frames(2581, 60)
assert(polls == before + 60, "never throttle a join")
view.continued, session.owner, session.hydrated, session.dirty = first, first, true, false
before = polls
frames(2641, 600)
assert(polls == before + 10 and enabled)
owner, view.page = string.rep("b", 64), "profile"
assert(account.background(view, false) and account.owner() == owner)
before = polls
frames(3241, 60)
assert(polls == before + 60, "signed services must keep running")
print("Guest storage refusal: 1800 menu frames, polls", idlePolls, "one attempt, recovery and signed sync passed")
-- A browser menu gives Entity's work one frame and the account check the next,
-- unless that work may have changed the account.
do
  local current, works, checks, news = first, 0, 0, false
  account.install({ records = function() checks = checks + 1
      return '{"status":"done","game_progress":"account-v1","account":"' .. current .. '","temporary":true}' end,
    dew = function() return '{"units":5}' end,
    pumpAccounts = function() works = works + 1 return news end })
  local web = { now = 0, page = "title", web = true, continued = first, progressSession = { owner = first, hydrated = true } }
  assert(not account.background(web, false) and works == 1 and checks == 0)
  assert(account.background(web, false) and account.owner() == first and works == 1 and checks == 1)
  web.now = 2
  account.background(web, false)
  account.dew("balance")
  assert(not account.background(web, false) and works == 2 and checks == 2)
  account.dew("balance")
  account.check()
  assert(checks == 2, "reading a balance keeps the account status")
  current, news, web.now = string.rep("c", 64), true, 4
  assert(account.background(web, false) and account.owner() == current and works == 3 and checks == 3)
end
-- Game storage may open first. Only the device guest can be bound then.
local shared = require("../game/profile/shared_progress")
local localRecords = require("../game/profile/local_records")
local files, waiting, calls = {}, true, 0
love = { filesystem = {
  isReady = function() return true end, flush = function() return true end,
  isMissing = function(name) return files[name] == nil end,
  read = function(name) return files[name] end,
  write = function(name, text) files[name] = text; return true end,
} }
local host = { records = function(request)
  assert(request == '{"operation":"status"}')
  calls = calls + 1
  return waiting and '{"status":"unavailable"}' or status()
end, temporaryAccounts = function() error("attempted key creation before profile opened") end }
local function start()
  account.install(host)
  account.pump(false)
  assert(account.owner() == nil)
  account.pump(false, true)
  assert(account.owner() == "", "local game must open without a profile")
  local state = shared.new("shovey.classic", localRecords.host())
  shared.pump(state, 0, false)
  assert(state.bound and state.owner == "" and state.durable)
  return state
end
local state = start()
assert(shared.save(state, 1, true))
state = start()
assert(state.record.completed == "1")
view = { now = 0, page = "title", progressSession = state, allowTemporary = true }
for i = 1, 120 do
  view.now = i / 60
  account.background(view, false)
  shared.pump(state, view.now, false)
end
assert(calls < 30 and account.owner() == "")
waiting, view.now = false, 4
assert(account.background(view, false) and account.owner() == owner)
assert(shared.pump(state, 4, false) == 2 and not state.bound)
assert(not files[shared.name(owner, "shovey.classic")])
waiting = true
account.pump()
account.pump(false, true)
assert(account.owner() == nil, "a later outage cannot silently sign an account out to guest")
before = calls
for i = 0, 119 do
  view.now = 5 + i / 60
  account.background(view, false)
end
print("Unavailable profile reads over 120 frames", calls - before)
assert(calls > before and calls - before <= 20 and account.owner() == nil)
waiting, view.now = false, 7.2
assert(account.background(view, false) and account.owner() == owner)
print("Unresolved profile starts offline, guest win survives restart and stays out of an unrelated account")
os.exit(0)
