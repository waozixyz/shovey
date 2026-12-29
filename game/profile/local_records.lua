local account = require("./account")
local records = {}
function records.host()
  local lastPath
  return {
    read = function(path) lastPath = path; return love.filesystem.read(path) end,
    write = function(path, value) return love.filesystem.write(path, value) end,
    ready = function() return love.filesystem.isReady() end,
    flush = function() return love.filesystem.flush() end,
    missing = function() return lastPath ~= nil and love.filesystem.isMissing(lastPath) end,
    openingGuest = account.openingGuest,
    service = account.records,
    dew = account.dew,
  }
end
return records
