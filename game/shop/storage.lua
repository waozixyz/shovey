local storage = {}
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

function storage.write(name, data)
  if not love.filesystem.isReady() or not love.filesystem.write(name, data) then return false end
  return flush(name), true
end

function storage.restore(name, previous)
  local restored
  if previous then
    restored = love.filesystem.write(name, previous)
  else
    restored = love.filesystem.remove(name)
  end
  return restored and flush(name)
end

return storage
