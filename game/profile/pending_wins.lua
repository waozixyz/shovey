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
  local request = storage.read(slot)
  if not request then return end
  local size = 0
  if request:sub(1, 1) ~= "{" then
    size = paths.number(tonumber(request))
    if size <= paths.CHUNK or size > paths.ACTIONS + paths.TRACE_BYTES + 1024 then return end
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
  local body = request
  if #request > paths.CHUNK then
    if not paths.chunksSave(love.filesystem, slot, "body", request) then return false end
    body = tostring(#request)
  end
  -- Stage the body first. Publishing the index flushes both together.
  if not love.filesystem.write(slot, body) then return false end
  state.checked = nil
  return storage.write(name, first .. " " .. (last + 1))
end

-- One request per pass. Never change the destination on account switches.
function pending.pump(state, owner, now, submit)
  if owner == nil or state.checked == owner then return end
  if state.owner == owner and now < state.nextAt then return end
  state.owner, state.nextAt = owner, now + 1
  local name = key(owner)
  local first, last = bounds(name)
  if not first then return end
  if last == 0 then state.checked = owner; return end
  local slot = name .. "." .. first
  local request, size = readSlot(slot)
  local proof = paths.decode(request)
  if proof.expected_owner ~= owner or proof.operation ~= "put" or proof.game ~= "shovey.classic" then return end
  local status = paths.decode(submit(request)).status
  if status ~= "done" then return end
  if first == last then
    if not storage.restore(name, nil) then return end
    state.checked = owner
  elseif not storage.write(name, (first + 1) .. " " .. last) then return end
  for index = 0, math.ceil(size / paths.CHUNK) - 1 do
    love.filesystem.remove(slot .. ".body." .. index)
  end
  storage.restore(slot, nil)
  state.nextAt = now
end

return pending
