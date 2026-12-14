local shared = require("./shared_progress")
local account = require("./account")
local coinRecords = require("../shop/coin_records")
local joined = {}

local function sessions(view)
  local all = { view.progressSession, view.achievements.session, view.rewards.shared }
  for _, session in ipairs(coinRecords.sessions(view.coinRecords)) do all[#all + 1] = session end
  return all
end

-- Compares the records another identity earned on this device into the
-- current account. Every record must be ready, so a partial pass repeats.
local function take(view, owner, previous)
  for _, session in ipairs(sessions(view)) do
    if not session.bound or session.owner ~= owner or not shared.join(session, previous) then return false end
  end
  return previous == "" or coinRecords.join(view.coinRecords, previous)
end

function joined.pump(view)
  local owner = account.owner()
  if not owner or owner == "" then return end
  local previous = account.replaced()
  if previous and take(view, owner, previous) then account.joined(previous) end
  -- A temporary account continues the progress this device had without one.
  if account.temporary() and view.continued ~= owner and take(view, owner, "") then view.continued = owner end
end

return joined
