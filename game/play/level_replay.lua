-- Replay one local winning route at a time without touching the active game.
local paths = require("./completion_path")
local rules = require("../puzzle/rules")
local actions = require("../puzzle/level_replay")
local replay = { LIMIT = 1000 }
replay.__index = replay

function replay.new(host)
  local state = setmetatable({ host = host }, replay)
  state:reset("")
  return state
end

function replay:reset(owner) self.owner, self.notices, self.check = owner, {}, nil end
function replay:setOwner(owner) if owner ~= self.owner then self:reset(owner) end end

local marked, mark
function replay.seenKey(level, owner)
  -- One owner opens many levels.
  if owner ~= marked then
    marked, mark = owner, 2166136261
    for at = 1, #owner do
      local word = bit.bxor(mark, string.byte(owner, at)) % 4294967296
      mark = ((word % 65536) * 16777619 + math.floor(word / 65536) * 403 * 65536) % 4294967296
    end
  end
  return "local.level.seen." .. string.format("%.0f", mark) .. "." .. level
end

function replay:seen(level, owner)
  local saved = paths.decode(self.host.read(replay.seenKey(level, owner)))
  if saved.owner == owner and type(saved.map_hash) == "string" and #saved.map_hash == 64 then return saved.map_hash end
end

function replay:opened(level, map, owner, currentMap)
  if owner == nil then return false end
  if level < 1 or level > replay.LIMIT or map ~= currentMap then return true end
  self:setOwner(owner)
  local hash = paths.mapHash(level, map)
  if not hash then return false end
  local saved = self:seen(level, owner) == hash
  if not saved then
    saved = self.host.write(replay.seenKey(level, owner), '{"owner":' .. paths.quote(owner) .. ',"map_hash":' .. paths.quote(hash) .. "}")
  end
  self.notices[level] = { checked = true, dot = false }
  if self.check and self.check.level == level then self.check = nil end
  return saved
end

function replay:finish(dot)
  self.notices[self.check.level] = { checked = true, dot = dot }
  self.check = nil
end

function replay:dot(level, map, completed, owner, defer)
  if owner == nil then self:setOwner(nil); return false end
  if level < 1 or level > replay.LIMIT then return false end
  self:setOwner(owner)
  if self.notices[level] then return self.notices[level].dot end
  if defer or self.check then return false end
  local check = { level = level, map = map, hash = paths.mapHash(level, map), game = {}, slot = 0, changed = false }
  self.check = check
  if not completed or not check.hash then self:finish(false); return false end
  local seen = self:seen(level, owner)
  if seen == check.hash then self:finish(false); return false end
  check.changed = seen ~= nil
  check.slots = math.max(0, paths.number(paths.decode(self.host.read("local.path.best." .. level .. ".index")).count))
  return false
end

function replay:cell(cell)
  local check = self.check
  if check.trace_at + 2 > #check.trace or tonumber(string.sub(check.trace, check.trace_at + 1, check.trace_at + 2), 16) ~= cell then
    check.same_trace = false
  end
  check.trace_at = check.trace_at + 2
end

function replay:pump(budget)
  local check = self.check
  if not check or budget < 1 then return end
  if not check.replaying then
    if check.slot >= check.slots then self:finish(check.changed); return end
    local prefix = "local.path.best." .. check.level .. "." .. check.slot
    check.slot = check.slot + 1
    local saved = paths.decode(self.host.read(prefix .. ".meta"))
    if saved.complete ~= true or saved.owner ~= self.owner or type(saved.map_hash) ~= "string" or #saved.map_hash ~= 64 then return end
    if saved.map_hash == check.hash then self:finish(false); return end
    check.changed = true
    local count, trace = paths.number(saved.actions), paths.number(saved.trace)
    if count < 1 or count > paths.ACTIONS or trace < 2 or trace > paths.TRACE_BYTES or trace % 2 ~= 0 then return end
    check.actions = paths.chunksRead(self.host, prefix, "a", count)
    check.trace = paths.chunksRead(self.host, prefix, "t", trace)
    if not check.actions or not check.trace then return end
    check.action_at, check.trace_at, check.same_trace = 0, 0, true
    if not rules.ShoveyLoadData(check.game, check.level, check.map) then self:finish(false); return end
    self:cell(check.game.player)
    check.replaying = true
  end
  for _ = 1, budget do
    if check.action_at >= #check.actions or not check.same_trace or check.game.lost then break end
    check.action_at = check.action_at + 1
    local action = string.sub(check.actions, check.action_at, check.action_at)
    local before = rules.ShoveyCopy(check.game)
    local frames
    if action >= "0" and action <= "3" then
      frames = actions.frames(check.game, tonumber(action))
      check.game = frames[#frames]
    elseif action == "f" or action == "t" then
      actions.action(check.game, action)
      frames = { check.game }
    else check.same_trace = false; break end
    local previous = before
    for _, next in ipairs(frames) do
      paths.frame(previous, next, function(cell) self:cell(cell) end)
      previous = next
    end
  end
  if check.action_at >= #check.actions or not check.same_trace or check.game.lost then
    if check.same_trace and check.game.won and check.trace_at == #check.trace then self:finish(false)
    else check.replaying = false end
  end
end

return replay
