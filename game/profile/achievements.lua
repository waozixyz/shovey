local account = require("./account")
local shared = require("./shared_progress")
local results = require("./level_results")
local collectibles = require("../shop/collectibles")
local locales = require("../i18n/locales")
local codec = require("../editor/codec")
local achievements = {}

-- The first column is the permanent bit in the account's earned record.
-- Never reorder a saved bit or recycle it when adding campaign content.
local rules = {
  { 1, "first", "wins", 1 },
  { 2, "ten", "wins", 10 },
  { 3, "fifty", "wins", 50 },
  { 4, "campaign", "wins" },
  { 5, "perfect", "stars", 1 },
  { 6, "expert", "stars", 10 },
  { 7, "finder", "items", 1 },
  { 8, "collection", "items", #collectibles.items },
  { 9, "secret", "chest", 1 },
}

-- The hosted profile draws these strokes in the active theme's badge color.
local icons = {
  first = "M5 22V3M5 4C10 0 14 8 20 4V14C14 18 10 10 5 14",
  ten = "M3 20H8V14H14V8H21M15 2L21 8L15 14",
  fifty = "M8 11L4 2H10L12 7L14 2H20L16 11M12 10A6 6 0 1 0 12 22A6 6 0 1 0 12 10ZM12 14V18",
  campaign = "M2 11L12 3L22 11M5 10V21H10V14H14V21H19V10",
  perfect = "M12 2L15 9L22 10L17 15L18 22L12 18L6 22L7 15L2 10L9 9Z",
  expert = "M3 7L8 12L12 4L16 12L21 7L19 18H5ZM6 21H18",
  finder = "M2 9L7 3H17L22 9L12 21ZM2 9H22M10 3L7 9L12 21L17 9L14 3",
  collection = "M3 4H10V11H3ZM14 4H21V11H14ZM3 15H10V22H3ZM14 18L17 21L22 15",
  secret = "M3 10V8C3 5 5 4 8 4H16C19 4 21 5 21 8V20H3ZM3 11H10M14 11H21M10 10H14V15H10ZM7 4V10M17 4V10",
}

function achievements.new(host)
  return { session = shared.new("shovey.achievements", host) }
end

-- Only the hosted profile needs JSON. The in-game awards view uses rows directly.
function achievements.snapshot(state)
  if not state.rows or state.owner ~= account.owner() then return "" end
  if not state.encoded then
    state.encoded = codec.encode({ owner = state.owner, achievements = state.rows })
  end
  return state.encoded
end

local function measure(view, owner)
  local counts = { wins = 0, stars = 0, items = 0, chest = 0 }
  -- Use the owner's sparse win record, never the highest unlocked level or
  -- the resumable board, which can belong to a different account.
  local completed = view.progressSession.record.completed
  for level = 1, math.min(#completed, view.campaign.count) do
    if string.sub(completed, level, level) == "1" then
      counts.wins = counts.wins + 1
      local score = results.classicBest(view, owner, level)
      if score.stars == 3 then counts.stars = counts.stars + 1 end
      if score.retryAt and (not counts.retryAt or score.retryAt < counts.retryAt) then counts.retryAt = score.retryAt end
    end
  end
  local book = collectibles.snapshot(view.now)
  if book then counts.items = book.count
  else counts.retryAt = math.min(counts.retryAt or math.huge, view.now + 1) end
  if view.rewards.owner == owner and view.rewards.chest > 0 then counts.chest = 1 end
  return counts
end

-- With OUT_OF_TIME the recount can wait once for the next turn.
function achievements.pump(view, playing, outOfTime)
  local state, progress = view.achievements, view.progressSession
  local session, owner = state.session, account.owner()
  shared.pump(session, view.now, playing, false)
  if owner == nil or not session.bound or not progress.bound or session.owner ~= owner or progress.owner ~= owner then
    state.owner, state.encoded, state.progress, state.rows = nil, nil, nil, nil
    return
  end
  local language = locales.code()
  if state.owner == owner and state.progress == progress.record and state.awards == session.record and state.campaign == view.campaign and
      state.language == language and state.chest == view.rewards.chest and
      state.rewardOwner == view.rewards.owner and not state.dirty and
      (not state.retryAt or playing or view.now < state.retryAt) then return end
  if outOfTime and state.owner and not state.waited and outOfTime() then
    state.waited = true
    return
  end
  state.waited = nil
  local counts = measure(view, owner)
  local rows, marks, changed = {}, {}, false
  for _, rule in ipairs(rules) do
    local bit, name, metric, target = rule[1], rule[2], rule[3], rule[4] or view.campaign.count
    local count = math.min(target, counts[metric])
    local earned = string.sub(session.record.completed, bit, bit) == "1"
    marks[bit] = count == target and "1" or "0"
    if count == target and not earned then changed = true end
    local key = "shovey_award_" .. name
    rows[#rows + 1] = {
      id = "shovey." .. name, title = locales.text(key), description = locales.text(key .. "_detail"),
      progress = count, target = target, awarded = earned or count == target,
      earned_day = 0, icon_source = icons[name],
    }
  end
  -- A single recount can unlock several awards. Persist them together and
  -- leave publication and any failed flush to the next session poll.
  if changed then shared.add(session, table.concat(marks)) end
  state.rows, state.owner, state.encoded = rows, owner, nil
  state.progress, state.awards, state.campaign = progress.record, session.record, view.campaign
  state.language, state.chest, state.rewardOwner = language, view.rewards.chest, view.rewards.owner
  state.dirty, state.retryAt = false, counts.retryAt
end

return achievements
