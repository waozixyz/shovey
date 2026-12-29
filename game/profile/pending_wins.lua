-- Entity's pending receipt covers a staged write. Keep the exact request
-- until it confirms local durability, even if Next replaces the checkpoint.
local storage = require("../shop/storage")
local paths = require("../play/completion_path")
local pending = {}

local function key(owner)
  return "earned.shovey.wins." .. (owner == "" and "guest" or owner) .. ".v1"
end

local function bounds(name)
  local text, missing = storage.read(name)
  if missing then return 1, 0 end
  if not text then return end
  local first, last = text:match("^(%d+) (%d+)$")
  first, last = paths.number(tonumber(first)), paths.number(tonumber(last))
  if first >= 1 and last >= first then return first, last end
end

local function readSlot(slot)
  local request, missing = storage.read(slot)
  -- A confirmed empty slot can remain after deletion if trimming the
  -- index failed. Unavailable storage or a refused read must still retry.
  if missing or request == "done" then return "done", 0, missing end
  if not request then return end
  local size = 0
  if request:sub(1, 1) ~= "{" then
    local accepted = request:match("^done (%d+)$")
    size = paths.number(tonumber(accepted or request))
    if size <= paths.CHUNK or size > paths.ACTIONS + paths.TRACE_BYTES + 1024 then return end
    if accepted then return "done", size end
    request = paths.chunksRead(storage, slot, "body", size)
  end
  return request, size
end

function pending.add(state, owner, request)
  local name = key(owner)
  local first, last = bounds(name)
  if not first then return false end
  -- Reading the index may just have finished a previously refused flush.
  -- A restart before checkpoint acknowledgement can replay the same win too.
  if last > 0 and readSlot(name .. "." .. last) == request then return true end
  local slot = name .. "." .. (last + 1)
  if state.head and state.head.slot == slot then state.head = nil end
  if state.owner == owner and state.receipts then state.receipts[last + 1] = nil end
  local body = request
  if #request > paths.CHUNK then
    -- Pass only the unflushed writer. Escaping the whole filesystem makes
    -- ZX treat unrelated .load calls as dynamic Lua file loads.
    local writer = { write = love.filesystem.write }
    if not paths.chunksSave(writer, slot, "body", request) then return false end
    body = tostring(#request)
  end
  -- Stage the body first. Publishing the index flushes both together.
  if not love.filesystem.write(slot, body) then return false end
  state.checked = nil
  return storage.write(name, first .. " " .. (last + 1))
end

-- One request per pass. Never change the destination on account switches.
function pending.pump(state, owner, now, submit)
  if state.owner ~= owner then
    state.cursor, state.head, state.receipts, state.owner = nil, nil, nil, nil
  end
  if owner == nil or state.checked == owner then return end
  if state.owner == owner and now < state.nextAt then return end
  state.owner, state.nextAt = owner, now + 1
  local name = key(owner)
  local first, last = bounds(name)
  if not first then return end
  if last == 0 then state.checked, state.head, state.receipts = owner, nil, nil; return end
  -- A bad read or a delayed receipt must not starve later wins. The cursor
  -- is disposable. Only the durable index and receipts survive a restart.
  local index = state.cursor or first
  if index < first or index > last then index = first end
  state.cursor = index < last and index + 1 or nil
  local slot = name .. "." .. index
  -- Keep at most one validated, immutable proof during provider delays.
  -- Still read the index on every pass, including after refused flushes.
  local head = index == first and state.head
  -- Later wins may be acknowledged before the head. Remember only their
  -- chunk lengths until cleanup succeeds, then the durable marker in gaps.
  local receipt = state.receipts and state.receipts[index]
  local request, size, missing
  if receipt == "done" then request, size = "done", 0
  elseif receipt then size = receipt
  elseif head and head.slot == slot then
    request, size = head.request, head.size
  else
    request, size, missing = readSlot(slot)
    if request ~= "done" then
      local proof = paths.decode(request)
      if proof.expected_owner ~= owner or proof.operation ~= "put" or proof.game ~= "shovey.classic" then return end
      if index == first then
        head = { slot = slot, request = request, size = size }
        state.head = head
      end
    end
  end
  if not receipt and request ~= "done" and not (head and head.done) then
    local status = paths.decode(submit(request)).status
    if status == "owner-changed" then state.head = nil end
    -- As in adoption, a permanent rejection ends delivery. The local
    -- best and campaign mark remain independent of this queue entry.
    if status ~= "done" and status ~= "rejected" then return end
    if head then head.done = true
    else
      state.receipts = state.receipts or {}
      state.receipts[index] = size
    end
  end
  -- Record acceptance before removing the first chunk. An interrupted
  -- cleanup then needs only the size, never an intact proof to resubmit.
  if size > 0 then
    local changed = request ~= "done"
    if changed then
      if not love.filesystem.write(slot, "done " .. size) then return end
      if head then head.request = "done" end
      if state.receipts then state.receipts[index] = nil end
    end
    for chunk = 0, math.ceil(size / paths.CHUNK) - 1 do
      local part = slot .. ".body." .. chunk
      if love.filesystem.remove(part) then changed = true
      elseif not love.filesystem.isMissing(part) then
        if changed then storage.flush(name) end
        return
      end
    end
  end
  local middle = index ~= first and index ~= last
  if middle then
    if request == "done" and size == 0 then
      state.nextAt = now
      return
    end
    if not love.filesystem.write(slot, "done") then return end
  else
    -- Remove the slot first. An interruption can leave an empty cell in
    -- the index, but never an unreachable proof outside the index.
    if not missing and not love.filesystem.remove(slot) and not love.filesystem.isMissing(slot) then
      if (request ~= "done" or size > 0) and love.filesystem.write(slot, "done") then
        if head then head.request, head.size = "done", 0 end
        if state.receipts then state.receipts[index] = "done" end
        storage.flush(name)
      end
      return
    end
    if first == last then
      if not love.filesystem.remove(name) then return end
    elseif index == first then
      if not love.filesystem.write(name, (first + 1) .. " " .. last) then return end
    elseif not love.filesystem.write(name, first .. " " .. (last - 1)) then return end
  end
  if not storage.flush(name) then return end
  if first == last then state.checked, state.receipts = owner, nil end
  if state.receipts then state.receipts[index] = middle and "done" or nil end
  if index == first then state.head = nil end
  if state.cursor then state.nextAt = now end
end

return pending
