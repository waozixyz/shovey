local storage = { version = 0 } -- counts the changes made through this file
local pending = {}

local function flush(name)
  local durable = love.filesystem.flush()
  pending[name] = not durable or nil
  return durable
end

-- A staged group retries its flush when its index is next read.
storage.flush = flush

function storage.read(name)
  if not name or not love.filesystem.isReady() or (pending[name] and not flush(name)) then return nil, false end
  local data = love.filesystem.read(name)
  return data, data == nil and love.filesystem.isMissing(name)
end

-- True once every change made here is stored for good.
function storage.settled() return next(pending) == nil end

function storage.write(name, data)
  storage.version = storage.version + 1
  if not love.filesystem.isReady() or not love.filesystem.write(name, data) then return false end
  return flush(name), true
end

function storage.restore(name, previous)
  local restored
  storage.version = storage.version + 1
  if previous then
    restored = love.filesystem.write(name, previous)
  else
    restored = love.filesystem.remove(name)
  end
  return restored and flush(name)
end

return storage
