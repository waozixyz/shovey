local json = require("../puzzle/json")
local shared = require("./shared_progress")
local levels = require("../puzzle/levels")
local par = require("../puzzle/level_par")
local progress = require("./progress")
local secret = require("../play/secret_travel")
local results = {}
local CLASSIC = "shovey.classic"

local function integer(value, minimum, maximum)
  return type(value) == "number" and value >= minimum and value <= maximum and value == math.floor(value)
end

-- Guest adoption alternates between the same two validated namespaces.
local current, previous
local function resultPrefix(pack, owner)
  if current and current.pack == pack and current.owner == owner then return current.prefix end
  if previous and previous.pack == pack and previous.owner == owner then return previous.prefix end
  local namespace = shared.name(owner, pack)
  if not namespace then return end
  local prefix = string.format("local.result.%.0f.", progress.checksum(namespace))
  previous, current = current, { pack = pack, owner = owner, prefix = prefix }
  return prefix
end

function results.key(pack, owner, level)
  if not integer(level, 1, 1003) then return end
  local prefix = resultPrefix(pack, owner)
  if prefix then return prefix .. string.format("%d", level) end
end

function results.score(moves, par)
  if not integer(moves, 1, 2147483647) then return { best_moves = 0, stars = 0, score = 0 } end
  if par <= 0 then return { best_moves = moves, stars = 1, score = 0 } end
  local score = math.floor(1000 * par / math.max(par, moves))
  -- Stars follow the displayed efficiency score, so rounding cannot make
  -- the same score earn different ratings on short and long routes.
  local stars = score >= 900 and 3 or score >= 600 and 2 or 1
  return { best_moves = moves, stars = stars, score = score }
end

local function decode(text, pack, owner, level)
  if type(text) ~= "string" or text == "" then return end
  local ok, record = pcall(json.decode, text)
  if ok and type(record) == "table" and record.pack == pack and record.owner == owner and record.level == level then
    return record
  end
end

function results.get(host, pack, owner, level, board, par, now)
  local key = results.key(pack, owner, level)
  if not key then return results.score(0, par) end
  local ready = host.ready()
  local text = ready and host.read(key)
  local record = decode(text, pack, owner, level)
  local score = results.score(record and record.board == board and record.moves or 0, par)
  -- Only confirmed absence can be cached indefinitely. The selector and
  -- awards share this deadline when a guest file is temporarily unreadable.
  if now and (not ready or (not text and not host.missing())) then score.retryAt = now + 1 end
  return score
end

function results.record(host, pack, owner, level, board, moves, won, win)
  if not won or not integer(moves, 1, 2147483647) or not integer(board, 0, 4294967295) then return false end
  local key = results.key(pack, owner, level)
  -- During a local win even an existing, possibly staged score will be
  -- confirmed by the group flush before it enters the upload set.
  if not key or not host.ready() or (not win and not host.flush()) then return false end
  local text = host.read(key)
  if not text or text == "" then
    if not host.missing() then return false end
  else
    local old = decode(text, pack, owner, level)
    if not old then return false end
    if old.board == board and integer(old.moves, 1, 2147483647) and old.moves <= moves then return true, old.moves end
  end
  return host.write(key, string.format('{"pack":"%s","owner":"%s","level":%d,"board":%.0f,"moves":%d}',
    pack, owner, level, board, moves)) and (win ~= nil or host.flush())
end

local function bestKey(level, board)
  return string.format("%d.%.0f", level, board)
end

-- One result was saved. Everything read before stays valid except that level.
local function saved(view, owner, level, board, moves)
  if view.levelResults then view.levelResults[level] = nil end
  local state, name = view.bestMoves, bestKey(level, board)
  if state and state.owner == owner and state.own then
    -- The upload set can contain several map versions. Only the last
    -- result written for a level occupies its local file.
    state.slots = state.slots or {}
    state.slots[level] = { name = name, moves = moves }
    if not state.own[name] or moves < state.own[name] then
      state.own[name], state.done = moves, false
    elseif moves > state.own[name] then
      state.done, state.taken = false, nil
    end
  end
end

-- A later board replaces the checkpoint. Journal failed writes and adopted
-- scores for absent boards, keeping the lowest count per revision.
local function journal(host, owner)
  local key = shared.name(owner, "shovey.scores")
  if not key or not host.ready() or not host.flush() then return end
  local text = host.read(key)
  if (not text or text == "") and host.missing() then return key, {} end
  local ok, entries = pcall(json.decode, text)
  if not ok or type(entries) ~= "table" then return end
  for name, moves in pairs(entries) do
    if type(name) ~= "string" or not name:match("^%d+%.%d+$") or not integer(moves, 1, 2147483647) then return end
  end
  return key, entries
end

local function saveJournal(host, key, entries)
  local parts = {}
  for id, count in pairs(entries) do parts[#parts + 1] = string.format('"%s":%d', id, count) end
  return host.write(key, "{" .. table.concat(parts, ",") .. "}") and host.flush()
end

local function defer(view, owner, level, board, moves)
  view.scoresChecked, view.scoresRetryAt = nil, nil
  local host = view.levelResultsHost
  local key, entries = journal(host, owner)
  if not key then return end
  local name = bestKey(level, board)
  if entries[name] and entries[name] <= moves then return end
  entries[name] = moves
  saveJournal(host, key, entries)
end

function results.retry(view, owner)
  if owner == nil or (view.scoresChecked == owner and
    (not view.scoresDeferred or view.scoresCampaign == view.campaign)) then return true end
  local now = view.now or 0
  if view.scoresRetryOwner == owner and view.scoresRetryAt and now < view.scoresRetryAt then return false end
  view.scoresRetryOwner, view.scoresRetryAt = owner, now + 1
  local host = view.levelResultsHost
  local key, entries = journal(host, owner)
  if not key then return false end
  local changed, failed = false, false
  for name, moves in pairs(entries) do
    local level = tonumber(name:match("^(%d+)"))
    if integer(level, 1, view.campaign.count) then
      local board = progress.ShoveyBoardMark(view.campaign, level)
      if name == bestKey(level, board) then
        local ok, existing = results.record(host, CLASSIC, owner, level, board, moves, true)
        if ok then
          saved(view, owner, level, board, existing or moves)
          if view.achievements then view.achievements.dirty = true end
          entries[name], changed = nil, true
        else failed = true end
      end
    end
  end
  -- Retire successes even when a different level is still unavailable.
  if changed and not saveJournal(host, key, entries) then return false end
  if failed then return false end
  -- Unmatched revisions stay dormant until their campaign returns. They
  -- are durable and must not block adoption or trigger per-frame retries.
  view.scoresDeferred = next(entries) and entries or nil
  view.scoresCampaign = view.scoresDeferred and view.campaign or nil
  view.scoresChecked, view.scoresRetryAt = owner, nil
  return true
end

-- The account's form of this device's results: the fewest moves per level and
-- map version. Only newly completed levels without a known slot need a read.
function results.give(view, owner, state)
  local host, completed = view.levelResultsHost, view.progressSession.record.completed
  local best, changed = state and state.own or {}, false
  local scanned, slots = state and state.completed, state and state.slots
  for level = 1, math.min(1003, #completed) do
    local key = completed:sub(level, level) == "1" and not (slots and slots[level]) and
      (not scanned or scanned:sub(level, level) ~= "1") and results.key(CLASSIC, owner, level)
    local text = key and host.read(key)
    if key and not text and not host.missing() then return nil end
    local record = key and decode(text, CLASSIC, owner, level)
    if record and integer(record.board, 0, 4294967295) and integer(record.moves, 1, 2147483647) then
      local name = bestKey(level, record.board)
      if not best[name] or record.moves < best[name] then best[name], changed = record.moves, true end
    end
  end
  if state and changed then state.done = false end
  return best
end

-- The account can store multiple revisions, even when the current device
-- cannot display them. Only send canonical keys for completed levels.
function results.mergeDeferred(best, deferred, completed)
  local changed = false
  for name, moves in pairs(deferred) do
    local number, mark = name:match("^(%d+)%.(%d+)$")
    local level, board = tonumber(number), tonumber(mark)
    if integer(level, 1, math.min(1003, #completed)) and completed:sub(level, level) == "1" and
      integer(board, 0, 4294967295) and name == bestKey(level, board) and
      (not best[name] or moves < best[name]) then
      best[name], changed = moves, true
    end
  end
  return changed
end

-- Keeps the results of the account that are better than this device's. A result
-- of another map version stays with the account. Returns whether one was kept.
function results.take(view, owner, best)
  local host, taken, retry = view.levelResultsHost, false, false
  local state = view.bestMoves
  local known = state and state.owner == owner and state.own or {}
  local slots = state and state.owner == owner and state.slots
  for name, moves in pairs(best) do
    local level = tonumber(string.match(name, "^(%d+)%.%d+$"))
    local slot = slots and slots[level]
    local current = slot and slot.name == name and slot.moves or (not slot and known[name])
    if integer(level, 1, view.campaign.count) and integer(moves, 1, 2147483647) and
      (not current or moves < current) then
      local board = progress.ShoveyBoardMark(view.campaign, level)
      if name == bestKey(level, board) then
        -- record flushes any previously staged result before comparing it.
        -- A retry can therefore find the right score already on disk.
        local ok, existing = results.record(host, CLASSIC, owner, level, board, moves, true)
        if not ok then
          retry = true
        elseif not existing or (state and state.retry) then
          saved(view, owner, level, board, existing or moves)
          taken = true
        end
      end
    end
  end
  return taken, retry
end

-- Apply matching scores immediately. Save other authorized revisions together
-- so a campaign update during adoption cannot orphan an earlier guest win.
function results.join(view, previous, owner)
  if not results.retry(view, previous) then return false end
  local host, completed = view.levelResultsHost, view.progressSession.record.completed
  local key, entries, changed
  local function carry(name, moves)
    if not key then
      key, entries = journal(host, owner)
      if not key then return false end
    end
    if not entries[name] or moves < entries[name] then
      entries[name], changed = moves, true
    end
    return true
  end
  if view.scoresDeferred then
    for name, moves in pairs(view.scoresDeferred) do
      local level = tonumber(name:match("^(%d+)"))
      if integer(level, 1, #completed) and completed:sub(level, level) == "1" and
        not carry(name, moves) then return false end
    end
  end
  for level = 1, math.min(1003, #completed) do
    if string.sub(completed, level, level) == "1" then
      local text = host.read(results.key(CLASSIC, previous, level))
      if not text and not host.missing() then return false end
      local old = decode(text, CLASSIC, previous, level)
      if old and level <= view.campaign.count and old.board == progress.ShoveyBoardMark(view.campaign, level) then
        if not results.record(host, CLASSIC, owner, level, old.board, old.moves, true) then return false end
      elseif old and integer(old.board, 0, 4294967295) and integer(old.moves, 1, 2147483647) and
        not carry(bestKey(level, old.board), old.moves) then return false end
    end
  end
  if changed and not saveJournal(host, key, entries) then return false end
  view.levelResults, view.bestMoves = nil, nil
  return true
end

function results.classicBest(view, owner, level)
  if level < 1 or level > view.campaign.count or secret.key(level) or owner == nil then
    return results.score(0, 0)
  end
  local cache = view.levelResults
  if not cache or cache.owner ~= owner or cache.campaign ~= view.campaign then
    cache = { owner = owner, campaign = view.campaign }
    view.levelResults = cache
  end
  local host = view.levelResultsHost
  local now, saved = view.now or 0, cache[level]
  if not saved or (saved.retryAt and now >= saved.retryAt) then
    local board = progress.ShoveyBoardMark(view.campaign, level)
    cache[level] = results.get(host, CLASSIC, owner, level, board, par(level, board), now)
  end
  return cache[level]
end

local function currentBoard(view)
  local path = view.completionPath
  local level = view.game.level
  return path and path.level == level and path.map == levels.ShoveyLevelData(view.campaign, level)
end

function results.classicScore(view)
  local level, moves = view.game.level, view.game.moves
  local map = currentBoard(view) and view.completionPath.map
  local rating = view.classicRating
  if rating and rating.level == level and rating.moves == moves and rating.map == map then
    return rating.result
  end
  local target = map and par(level, progress.ShoveyBoardMark(view.campaign, level)) or 0
  local result = results.score(moves, target)
  view.classicRating = { level = level, moves = moves, map = map, result = result }
  return result
end

function results.rememberClassic(view, knownBest, win)
  local game, path = view.game, view.completionPath
  local level, moves = game.level, game.moves
  if not game.won or game.lost or moves <= 0 or secret.key(level) or not currentBoard(view) or path.owner == nil then return true end
  if knownBest then
    moves = math.min(moves, knownBest)
  else
    local prefix = "local.path.best." .. level
    local index = path.decode(path.host.read(prefix .. ".index"))
    for slot = 0, path.number(index.count) - 1 do
      local text = path.host.read(prefix .. "." .. slot .. ".meta")
      if not text or text == "" then break end
      local old = path.decode(text)
      if old.complete == true and old.owner == path.owner and old.map_hash == path.map_hash and
        integer(old.moves, 1, moves - 1) then moves = old.moves end
    end
  end
  local board = progress.ShoveyBoardMark(view.campaign, level)
  local ok, existing = results.record(view.levelResultsHost, CLASSIC, path.owner, level, board, moves, true, win)
  if not ok then
    defer(view, path.owner, level, board, moves)
    return false
  end
  if win then
    win.score = function(durable)
      if durable then saved(view, path.owner, level, board, existing or moves)
      else defer(view, path.owner, level, board, moves) end
    end
  else
    saved(view, path.owner, level, board, existing or moves)
  end
  return true
end

return results
