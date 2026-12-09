local rules = require("../rules")
local replay = require("../level_replay")
local classic = require("./classic_rules")
local deadlocks = require("./classic_deadlocks")
local solver = {}
local letters = { "0", "1", "2", "3", "f", "t" }

function solver.start(game, limit)
  if game.lost then return { status = "never", count = 0 } end
  if game.won then return { status = "won", count = 0, route = "" } end
  local map = deadlocks.prepare(game)
  if deadlocks.blocked(game, map) then return { status = "never", count = 0 } end
  local root = rules.ShoveyCopy(game)
  local key = classic.key(root, root)
  return { root = root, queue = { { key = key } }, seen = { [key] = true },
    status = "running", head = 1, count = 1, limit = limit, map = map }
end

local function finish(search, status, route)
  search.status, search.route = status, route
  search.root, search.queue, search.seen, search.map = nil, nil, nil, nil
end

local function verify(search, node, letter)
  local backwards = { letter }
  while node.parent do
    backwards[#backwards + 1] = node.letter
    node = search.queue[node.parent]
  end
  local route = string.reverse(table.concat(backwards))
  local game = rules.ShoveyCopy(search.root)
  for index = 1, #route do replay.action(game, string.sub(route, index, index)) end
  if game.won and not game.lost then
    finish(search, "won", route)
  else
    finish(search, "unknown")
  end
end

function solver.step(search, budget)
  if search.status ~= "running" then return end
  for _ = 1, budget do
    local node = search.queue[search.head]
    if not node then finish(search, "never"); return end
    local game = classic.decode(node.key, search.root)
    for _, letter in ipairs(letters) do
      local nextGame = rules.ShoveyCopy(game)
      local changed = replay.action(nextGame, letter)
      if nextGame.won and not nextGame.lost then verify(search, node, letter); return end
      if not nextGame.lost and (changed or nextGame.direction ~= game.direction) then
        local key = classic.key(nextGame, search.root)
        if not search.seen[key] and not deadlocks.blocked(nextGame, search.map) then
          if search.count >= search.limit then finish(search, "unknown"); return end
          search.count = search.count + 1
          search.seen[key] = true
          search.queue[search.count] = { key = key, parent = search.head, letter = letter }
        end
      end
    end
    search.head = search.head + 1
  end
end

return solver
