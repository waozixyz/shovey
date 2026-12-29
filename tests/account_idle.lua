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
view.allowTemporary = true
view.page = "levels"
frames(600, 1800)
assert(attempts == 1 and not enabled and polls <= 61)
local idlePolls = polls - 11
view.page, view.now = "play", 40
account.background(view, true)
assert(attempts == 1)
writable, view.page = true, "title"
assert(account.background(view, false) and account.owner() == first and attempts == 2)
local before = polls
frames(2401, 60)
assert(polls == before + 60, "never throttle a join")
view.continued, session.owner, session.hydrated, session.dirty = first, first, true, false
before = polls
frames(2461, 600)
assert(polls == before + 10 and enabled)
owner, view.page = string.rep("b", 64), "profile"
assert(account.background(view, false) and account.owner() == owner)
before = polls
frames(3061, 60)
assert(polls == before + 60, "signed services must keep running")
print("Guest storage refusal: 1800 menu frames, polls", idlePolls, "one attempt, recovery and signed sync passed")
