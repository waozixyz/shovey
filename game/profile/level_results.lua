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

function results.key(pack, owner, level)
  local namespace = shared.name(owner, pack)
  if not namespace or not integer(level, 1, 1003) then return end
  local hash = 2166136261
  for at = 1, #namespace do
    local word = bit.bxor(hash, string.byte(namespace, at)) % 4294967296
    hash = ((word % 65536) * 16777619 + math.floor(word / 65536) * 403 * 65536) % 4294967296
  end
  return string.format("local.result.%.0f.%d", hash, level)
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

function results.get(host, pack, owner, level, board, par)
  local key = results.key(pack, owner, level)
  if not key or not host.ready() then return results.score(0, par) end
  local record = decode(host.read(key), pack, owner, level)
  return results.score(record and record.board == board and record.moves or 0, par)
end

function results.record(host, pack, owner, level, board, moves, won)
  if not won or not integer(moves, 1, 2147483647) or not integer(board, 0, 4294967295) then return false end
  local key = results.key(pack, owner, level)
  if not key or not host.ready() or not host.flush() then return false end
  local text = host.read(key)
  if not text or text == "" then
    if not host.missing() then return false end
  else
    local old = decode(text, pack, owner, level)
    if not old then return false end
    if old.board == board and integer(old.moves, 1, 2147483647) and old.moves <= moves then return true end
  end
  return host.write(key, string.format('{"pack":"%s","owner":"%s","level":%d,"board":%.0f,"moves":%d}',
    pack, owner, level, board, moves)) and host.flush()
end

-- Scores are local to a board revision. Carry across only matching boards
-- and keep the better move count if both identities solved the same level.
function results.join(view, previous, owner)
  local host, completed = view.levelResultsHost, view.progressSession.record.completed
  for level = 1, math.min(view.campaign.count, #completed) do
    if string.sub(completed, level, level) == "1" then
      local text = host.read(results.key(CLASSIC, previous, level))
      if not text and not host.missing() then return false end
      local old = decode(text, CLASSIC, previous, level)
      if old and old.board == progress.ShoveyBoardMark(view.campaign, level) and
        not results.record(host, CLASSIC, owner, level, old.board, old.moves, true) then return false end
    end
  end
  view.levelResults = nil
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
  if not cache[level] then
    if not host.ready() then return results.score(0, 0) end
    local board = progress.ShoveyBoardMark(view.campaign, level)
    cache[level] = results.get(host, CLASSIC, owner, level, board, par(level, board))
  end
  return cache[level]
end

local function currentBoard(view)
  local path = view.completionPath
  local level = view.game.level
  return path and path.level == level and path.map == levels.ShoveyLevelData(view.campaign, level)
end

function results.classicScore(view)
  local target = 0
  if currentBoard(view) then
    local level = view.game.level
    target = par(level, progress.ShoveyBoardMark(view.campaign, level))
  end
  return results.score(view.game.moves, target)
end

function results.rememberClassic(view)
  local game, path = view.game, view.completionPath
  local level, moves = game.level, game.moves
  if not game.won or game.lost or moves <= 0 or secret.key(level) or not currentBoard(view) or path.owner == nil then return true end
  local prefix = "local.path.best." .. level
  local index = path.decode(path.host.read(prefix .. ".index"))
  for slot = 0, path.number(index.count) - 1 do
    local text = path.host.read(prefix .. "." .. slot .. ".meta")
    if not text or text == "" then break end
    local old = path.decode(text)
    if old.complete == true and old.owner == path.owner and old.map_hash == path.map_hash and
      integer(old.moves, 1, moves - 1) then moves = old.moves end
  end
  local saved = results.record(view.levelResultsHost, CLASSIC, path.owner, level, progress.ShoveyBoardMark(view.campaign, level), moves, true)
  if saved and view.levelResults then view.levelResults[level] = nil end
  return saved
end

return results
