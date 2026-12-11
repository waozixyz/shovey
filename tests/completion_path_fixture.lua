local paths = require("../game/play/completion_path")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local moves = require("../game/puzzle/level_replay")
local fixture = {}

function fixture.map(changes)
  local layers = { {}, {}, {} }
  for layer = 1, 3 do for at = 0, 239 do layers[layer][at] = 0 end end
  layers[1][13], layers[1][15] = 10, 7
  for _, edit in ipairs(changes or {}) do layers[edit[1] + 1][edit[2]] = edit[3] end
  local parts = {}
  for layer = 1, 3 do for at = 0, 239 do parts[#parts + 1] = string.format("%02x", layers[layer][at]) end end
  return table.concat(parts)
end

function fixture.new()
  local host = { records = {}, calls = 0, writes = 0, status = "done", campaign = { count = 175, boards = {} } }
  host.read = function(name) return host.records[name] or "" end
  host.write = function(name, text)
    if host.refuse then return false end
    assert(#name < 64 and #text < 65536 and string.sub(name, 1, 6) == "local.")
    host.records[name], host.writes = text, host.writes + 1
    return true
  end
  host.checkpoint = function(game) return engine.ShoveySave(host.campaign, game) end
  host.submit = function(request)
    host.calls, host.submitted = host.calls + 1, paths.decode(request)
    return '{"status":"' .. host.status .. '","queued":true}'
  end
  return host
end

function fixture.start(host, level, map, owner)
  host.campaign.boards[level] = map
  local game = {}
  assert(rules.ShoveyLoadData(game, level, map))
  local path = paths.new(host)
  path:start(game, map, owner or "first")
  return path, game
end

function fixture.act(path, game, action)
  local before = rules.ShoveyCopy(game)
  local frames, changed
  if action == "f" or action == "t" then changed = moves.action(game, action); frames = { game }
  else frames, changed = moves.frames(game, tonumber(action)) end
  game = frames[#frames]
  if changed or game.direction ~= before.direction then path:action(before, frames, action) end
  return game
end

function fixture.win(host, level, map, route, owner)
  local path, game = fixture.start(host, level, map, owner)
  for at = 1, #route do game = fixture.act(path, game, string.sub(route, at, at)) end
  assert(game.won and path:keepBest(game))
  return path, game
end

return fixture
