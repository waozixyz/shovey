-- Route evidence is a device record until a win reaches the account host.
local levels = require("../puzzle/levels")
local rules = require("../puzzle/rules")
local json = require("../puzzle/json")
local sha256 = require("ziran/crypto/sha256").sha256
local path = { INLINE = 8192, CHUNK = 49152, ACTIONS = 60000, TRACE_BYTES = 240000 }
path.__index = path

function path.decode(text)
  if type(text) ~= "string" then return {} end
  local ok, value = pcall(json.decode, text)
  return ok and type(value) == "table" and value or {}
end

function path.number(value)
  return type(value) == "number" and value >= 0 and value <= 2147483647 and value == math.floor(value) and value or -1
end

function path.quote(text)
  return '"' .. string.gsub(text, '[%z\1-\31\\"]', function(c)
    if c == '"' or c == '\\' then return '\\' .. c end
    return string.format("\\u%04x", string.byte(c))
  end) .. '"'
end

function path.mapHash(level, map)
  if path.number(level) < 1 or level > 4096 or type(map) ~= "string" or #map ~= 1440 or string.find(map, "[^0-9a-f]") then return nil end
  return sha256("shovey.classic.map.v1\n" .. level .. "\n" .. map)
end

function path.new(host)
  local state = setmetatable({ host = host }, path)
  state:clear()
  return state
end

function path:clear()
  self.level, self.owner, self.map_hash, self.map = 0, "", "", ""
  self.actions, self.trace, self.complete, self.submitted = "", "", false, false
  self.rejected, self.retryAt = false, nil
  self.bank, self.saved_actions, self.saved_trace = 0, 0, 0
end

function path:cell(cell)
  if cell < 0 or cell >= rules.SHOVEY_CELLS or #self.trace + 2 > path.TRACE_BYTES then self.complete = false; return end
  self.trace = self.trace .. string.format("%02x", cell)
end

function path:start(game, map, owner, fresh)
  local old = path.decode(self.host.read("local.path.meta"))
  self:clear()
  self.bank, self.level, self.owner = old.bank == 0 and 1 or 0, game.level, owner
  self.map_hash = path.mapHash(game.level, map) or ""
  if self.map_hash == "" then return end
  self.map = map
  local initial = {}
  self.complete = (fresh or rules.ShoveyLoadData(initial, game.level, map) and
    self.host.checkpoint(game) == self.host.checkpoint(initial)) and not game.won and not game.lost and owner ~= nil
  self:cell(game.player)
end

function path.frame(before, after, visit)
  local entrance = rules.ShoveyNeighbor(before.player, after.direction)
  if after.teleports > before.teleports and entrance >= 0 and
    (before.ground[entrance] == 8 or rules.ShoveyColorPortal(before.ground[entrance])) then
    visit(entrance); visit(after.player)
  elseif before.player ~= after.player then visit(after.player) end
end

local function appendAction(self, level, action)
  if self.level ~= level or self.map_hash == "" then return false end
  if #self.actions >= path.ACTIONS then self.complete = false; return end
  self.actions = self.actions .. (type(action) == "string" and action or action < 0 and "f" or tostring(action))
  return true
end

function path:walk(game)
  if appendAction(self, game.level, game.direction) then self:cell(game.player) end
end

function path:action(before, frames, action)
  if #frames == 0 or not appendAction(self, before.level, action) then return end
  local previous = before
  for _, next in ipairs(frames) do
    path.frame(previous, next, function(cell) self:cell(cell) end)
    previous = next
  end
end

function path.chunksSave(host, prefix, kind, value, saved)
  saved = saved or 0
  if saved >= #value then return true end
  local at = math.floor(saved / path.CHUNK) * path.CHUNK
  while at < #value do
    if not host.write(prefix .. "." .. kind .. "." .. math.floor(at / path.CHUNK), string.sub(value, at + 1, at + path.CHUNK)) then return false end
    at = at + path.CHUNK
  end
  return true
end

function path.chunksRead(host, prefix, kind, count)
  local chunks, at = {}, 0
  while at < count do
    local size = math.min(path.CHUNK, count - at)
    local value, missing = host.read(prefix .. "." .. kind .. "." .. math.floor(at / path.CHUNK))
    if not value and missing == false then return nil, true end
    if type(value) ~= "string" or #value < size then return nil end
    chunks[#chunks + 1] = string.sub(value, 1, size)
    at = at + size
  end
  return table.concat(chunks)
end

local function quotedOwner(self)
  if self.owner == nil then return "null" end
  if self.quoted ~= self.owner then self.quoted, self.quotedText = self.owner, path.quote(self.owner) end
  return self.quotedText
end

function path:metadata(game, checkpoint, deviceOnly, inline)
  -- Both start and restore validate the hexadecimal map and its digest.
  -- ShoveySave emits only a P1/P2/P3 header and hexadecimal bytes. Keep
  -- escaping the owner, which can also come from a restored record.
  local text = string.format('{"format":%d,"bank":%d,"level":%d,"moves":%d,"actions":%d,"trace":%d,"complete":%s,"submitted":%s,"owner":%s,"map_hash":"%s"',
    inline and 2 or 1, self.bank, self.level, game.moves, #self.actions, #self.trace, tostring(self.complete), tostring(self.submitted), quotedOwner(self), self.map_hash)
  if inline then
    -- The move alphabet and hex trace cannot contain JSON delimiters.
    text = text .. ',"route":"' .. self.actions .. '","cells":"' .. self.trace .. '"'
  end
  if deviceOnly then text = text .. ',"device_only":true' end
  if checkpoint then text = text .. ',"map":"' .. self.map .. '","checkpoint":"' .. checkpoint .. '"' end
  return text .. "}"
end

function path:save(game, checkpoint)
  if self.level ~= game.level or self.map_hash == "" then return true end
  -- A normal move needs one proof write. Keep published bests and large
  -- proofs chunked. On crossing the limit both chunks must start at zero.
  if #self.actions + #self.trace <= path.INLINE then
    if not self.host.write("local.path.meta", self:metadata(game, checkpoint or self.host.checkpoint(game), false, true)) then return false end
    self.saved_actions, self.saved_trace = 0, 0
    return true
  end
  local prefix = "local.path." .. self.bank
  if not path.chunksSave(self.host, prefix, "a", self.actions, self.saved_actions) or
    not path.chunksSave(self.host, prefix, "t", self.trace, self.saved_trace) or
    not self.host.write("local.path.meta", self:metadata(game, checkpoint or self.host.checkpoint(game))) then return false end
  self.saved_actions, self.saved_trace = #self.actions, #self.trace
  return true
end

function path:restore(game)
  local saved = path.decode(self.host.read("local.path.meta"))
  if (saved.format ~= 1 and saved.format ~= 2) or saved.level ~= game.level or saved.checkpoint ~= self.host.checkpoint(game) then return false end
  local actions, trace = path.number(saved.actions), path.number(saved.trace)
  local unknownOwner = saved.owner == json.null
  if (saved.bank ~= 0 and saved.bank ~= 1) or actions < 0 or actions > path.ACTIONS or trace < 2 or
    trace > path.TRACE_BYTES or trace % 2 ~= 0 or (not unknownOwner and (type(saved.owner) ~= "string" or #saved.owner > 64)) or
    type(saved.map_hash) ~= "string" or #saved.map_hash ~= 64 or path.mapHash(game.level, saved.map) ~= saved.map_hash then return false end
  local moves, cells
  if saved.format == 2 then
    moves, cells = saved.route, saved.cells
    if actions + trace > path.INLINE or type(moves) ~= "string" or type(cells) ~= "string" or
        #moves ~= actions or #cells ~= trace then return false end
  else
    local prefix = "local.path." .. saved.bank
    moves = path.chunksRead(self.host, prefix, "a", actions)
    cells = path.chunksRead(self.host, prefix, "t", trace)
  end
  if not moves or not cells or string.find(moves, "[^0123ft]") or string.find(cells, "[^0-9a-f]") then return false end
  for cell in string.gmatch(cells, "..") do if tonumber(cell, 16) >= rules.SHOVEY_CELLS then return false end end
  self:clear()
  self.level, self.bank, self.owner, self.map, self.map_hash = game.level, saved.bank, saved.owner, saved.map, saved.map_hash
  if unknownOwner then self.owner = nil end
  self.actions, self.trace, self.complete, self.submitted = moves, cells, saved.complete == true and not unknownOwner, saved.submitted == true
  if saved.format == 1 then self.saved_actions, self.saved_trace = actions, trace end
  return true
end

-- A short minimum and a qualifying (ten move) minimum are retained separately.
-- With WORK it answers nothing after writing the route itself, and the next call
-- adds the rest.
function path:keepBest(game, work)
  if work and work.route then
    local route = work.route
    work.route = nil
    return self:addBest(game, route)
  end
  if not game.won or not self.complete or self.map_hash == "" or self.owner == nil then return true end
  local prefix = "local.path.best." .. game.level
  local indexKey = prefix .. ".index"
  -- An unavailable index is not an empty history. Never reuse published
  -- slots, even if a metadata file has gone missing.
  local index, missing = self.host.read(indexKey)
  if (not index or index == "") and missing == false then return false end
  local count = 0
  if index and index ~= "" then
    count = path.number(path.decode(index).count)
    if count < 0 then return false end
  end
  local best, eligible = 2147483647, 2147483647
  for slot = 0, count - 1 do
    local text, absent = self.host.read(prefix .. "." .. slot .. ".meta")
    if not text and absent == false then return false end
    local old = path.decode(text)
    local moves = path.number(old.moves)
    if old.complete == true and moves > 0 and old.owner == self.owner and old.map_hash == self.map_hash then
      best = math.min(best, moves)
      if moves >= 10 then eligible = math.min(eligible, moves) end
    end
  end
  if game.moves >= best and (game.moves < 10 or game.moves >= eligible) then return true, best end
  local deviceOnly = false
  if self.owner == "" and self.host.guestTransferable then
    local eligible = self.host.guestTransferable()
    if eligible == nil then return false end
    deviceOnly = not eligible
  end
  local slot = prefix .. "." .. count
  if not path.chunksSave(self.host, slot, "a", self.actions) or not path.chunksSave(self.host, slot, "t", self.trace) then
    return false
  end
  local route = { slot = slot, index = indexKey, count = count, best = best, deviceOnly = deviceOnly }
  if work then work.route = route; return nil end
  return self:addBest(game, route)
end

function path:addBest(game, route)
  if not self.host.write(route.slot .. ".meta", self:metadata(game, false, route.deviceOnly)) then return false end
  return self.host.write(route.index, '{"count":' .. (route.count + 1) .. "}"), math.min(route.best, game.moves)
end

local function requestBody(self, game, owner)
  return '{"operation":"put","expected_owner":' .. path.quote(owner) ..
    ',"game":"shovey.classic","level":' .. game.level .. ',"map_hash":' .. path.quote(self.map_hash) ..
    ',"moves":' .. game.moves .. ',"actions":' .. path.quote(self.actions) .. ',"trace":' .. path.quote(self.trace) ..
    ',"evidence_complete":' .. tostring(self.complete) .. "}"
end

-- What submit sends. A win that saves over several frames makes it ahead.
function path:request(game)
  -- Temporary profiles have no signed queue of their own.
  local owner = self.host.evidenceOwner and self.host.evidenceOwner(self.owner) or self.owner
  return { owner = owner, body = requestBody(self, game, owner) }
end

function path:submit(game, localFirst, ready)
  if not game.won or self.submitted or self.level ~= game.level or self.map_hash == "" or self.owner == nil then return 0 end
  ready = ready or self:request(game)
  local owner, request = ready.owner, ready.body
  -- Keep provider work out of the winning input. The owner-scoped queue
  -- flushes the exact proof before Next can replace the active checkpoint.
  local flushed
  if localFirst and self.host.defer then
    -- A duplicate request is already safe but did not flush new files.
    local accepted, wrote = self.host.defer(owner, request)
    if wrote then flushed = accepted end
    if accepted then
      self.submitted = true
      return 1, flushed
    end
  end
  local status = path.decode(self.host.submit(request)).status
  self.submitted = status == "done"
  if not localFirst and status ~= "rejected" and not self.submitted and self.host.defer then
    self.submitted = self.host.defer(owner, request)
  end
  self.rejected = status == "rejected"
  return status == "owner-changed" and 2 or 1, flushed
end

-- Recover a checkpoint saved before the local handoff finished.
function path:retry(game, owner, now)
  if self.submitted or self.rejected or not game.won or self.level ~= game.level or
    owner == nil or self.owner ~= owner or self.map_hash == "" or (self.retryAt and now < self.retryAt) then return end
  self.retryAt = now + 1
  if not self:keepBest(game) then return false end
  self:submit(game)
  return self.submitted and self:save(game)
end

local function retryAdoption(cursor, now)
  cursor.retryAt = now and now + 1
  return false
end

-- Requeue saved routes only for a temporary profile joining or signing up. The
-- device-wide Entity guest queue can also contain other profiles' proofs.
-- Entity deduplicates by body and reports done on local durability, offline too.
function path.adopt(host, cursor, limit, now)
  if now and cursor.retryAt and now < cursor.retryAt then return false end
  cursor.retryAt = nil
  -- The saved route is immutable. Retain one request while Entity finishes
  -- the local write. Changing owners or restarting creates a new cursor.
  if cursor.request then
    -- After one delayed retry, let the owner's durable queue take over so
    -- another route can advance even while this receipt is outstanding.
    local status = path.decode(host.submit(cursor.request)).status
    -- Entity rejects invalid evidence permanently. Leave the original on
    -- disk and continue the scan, as for locally invalid evidence.
    if status ~= "done" and status ~= "rejected" and (not host.defer or not host.defer(cursor.owner, cursor.request)) then
      return retryAdoption(cursor, now)
    end
    cursor.request = nil
    cursor.slot = cursor.slot + 1
  end
  for _ = 1, 8 do
    if cursor.level == limit + 1 then cursor.level = levels.CHEST_LEVEL end
    if cursor.level > levels.CHEST_LEVEL then return true end
    local prefix = "local.path.best." .. cursor.level
    if not cursor.count then
      local text, missing = host.read(prefix .. ".index")
      if not text and not missing then return retryAdoption(cursor, now) end
      cursor.count = path.number(path.decode(text).count)
    end
    if cursor.slot >= cursor.count then
      cursor.level, cursor.slot, cursor.count = cursor.level + 1, 0, nil
    else
      local slot = prefix .. "." .. cursor.slot
      local text, missing = host.read(slot .. ".meta")
      if not text and not missing then return retryAdoption(cursor, now) end
      local saved = path.decode(text)
      local actions, trace = path.number(saved.actions), path.number(saved.trace)
      if saved.format == 1 and saved.complete == true and saved.level == cursor.level and
        (saved.owner == cursor.previous or (cursor.guest and saved.owner == "" and not saved.device_only)) and
        path.number(saved.moves) >= 0 and saved.moves <= 1000000000 and
        type(saved.map_hash) == "string" and #saved.map_hash == 64 and not saved.map_hash:find("[^0-9a-f]") and
        actions > 0 and actions <= path.ACTIONS and trace >= 2 and trace <= path.TRACE_BYTES and trace % 2 == 0 then
        saved.host = host
        local retry
        saved.actions, retry = path.chunksRead(host, slot, "a", actions)
        if retry then return retryAdoption(cursor, now) end
        saved.trace, retry = path.chunksRead(host, slot, "t", trace)
        if retry then return retryAdoption(cursor, now) end
        if saved.actions and saved.trace and not saved.actions:find("[^0123ft]") and not saved.trace:find("[^0-9a-f]") then
          local request = requestBody(saved, saved, cursor.owner)
          local status = path.decode(host.submit(request)).status
          if status ~= "done" and status ~= "rejected" then
            cursor.request = request
            return retryAdoption(cursor, now)
          end
        end
      end
      cursor.slot = cursor.slot + 1
    end
  end
  return false
end

return path
