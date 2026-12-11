local account = require("../game/profile/account")
local fixture = {}

function fixture.new()
  local state = { owner = "", ready = true, writable = true, flushable = true, writes = 0, flushes = 0,
    staged = { language = "en" }, durable = { language = "en" }, a = string.rep("a", 64), b = string.rep("b", 64) }
  account.owner = function() return state.owner end
  love = { filesystem = {
    isReady = function() return state.ready end,
    isMissing = function(name) return state.staged[name] == nil end,
    read = function(name) return state.staged[name] end,
    write = function(name, text)
      if not state.writable then return false end
      state.writes = state.writes + 1
      state.staged[name] = text
      return true
    end,
    remove = function(name) state.staged[name] = nil; return true end,
    flush = function()
      state.flushes = state.flushes + 1
      if not state.flushable then return false end
      state.durable = {}
      for name, text in pairs(state.staged) do state.durable[name] = text end
      return true
    end,
  } }
  function state:reload()
    self.staged = {}
    for name, text in pairs(self.durable) do self.staged[name] = text end
  end
  return state
end

return fixture
