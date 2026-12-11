local json = require("../puzzle/json")
local shared = require("./shared_progress")
local results = {}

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
  local stars = moves <= math.floor(par * 11 / 10) and 3 or moves <= math.floor((par * 3 + 1) / 2) and 2 or 1
  return { best_moves = moves, stars = stars, score = math.floor(1000 * par / math.max(par, moves)) }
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

return results
