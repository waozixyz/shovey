local shared = require("./shared_progress")
local account = require("./account")
local coinRecords = require("../shop/coin_records")
local collectibles = require("../shop/collectibles")
local results = require("./level_results")
local storage = require("../shop/storage")
local joined = {}
local marker = coinRecords.guestMarker

-- Entity can finish creating the first local key while a board is open.
-- Never carry the board over to a replacement account or a later sign-out.
function joined.continuesGuest(previous)
  if previous ~= "" or not account.temporary() or account.replaced() then return false end
  local taken, missing = storage.read(marker)
  return missing or taken == account.owner()
end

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
  if previous ~= "" and not coinRecords.join(view.coinRecords, previous) then return false end
  if not collectibles.join(previous, owner) or not results.join(view, previous, owner) then return false end
  view.achievements.dirty = true
  return true
end

function joined.pump(view)
  local owner = account.owner()
  if not owner or owner == "" then return end
  local previous = account.replaced()
  if previous and take(view, owner, previous) then account.joined(previous) end
  -- Only the first temporary account inherits this device's old guest
  -- records. A later sign-out must not give them to another player.
  if not account.temporary() or view.continued == owner then return end
  local taken, missing = storage.read(marker)
  if taken or (missing and view.coinRecords.taken == owner and take(view, owner, "") and storage.write(marker, owner)) then
    view.continued = owner
    local path = view.completionPath
    if (missing or taken == owner) and path.owner == "" then path.owner = owner end
  end
end

return joined
