local rules = require("../puzzle/rules")
local replay = require("../puzzle/level_replay")
local classic = require("./classic_rules")
local deadlocks = require("./classic_deadlocks")
local estimate = require("./classic_estimate")
local solver = {}
local letters = { "0", "1", "2", "3", "f", "t" }
local stepPowers = bit.bor(rules.SHOVEY_TRAIL, rules.SHOVEY_REVERSE, rules.SHOVEY_SLIDE)

local function ahead(first, second)
  return first.cost < second.cost or (first.cost == second.cost and first.order < second.order)
end

local function enqueue(queue, node)
  local index = #queue + 1
  while index > 1 do
    local parent = math.floor(index / 2)
    if not ahead(node, queue[parent]) then break end
    queue[index] = queue[parent]
    index = parent
  end
  queue[index] = node
end

local function dequeue(queue)
  local first = queue[1]
  if #queue < 2 then queue[1] = nil; return first end
  local last = table.remove(queue)
  local index = 1
  while index * 2 <= #queue do
    local child = index * 2
    if queue[child + 1] and ahead(queue[child + 1], queue[child]) then child = child + 1 end
    if not ahead(queue[child], last) then break end
    queue[index] = queue[child]
    index = child
  end
  queue[index] = last
  return first
end

function solver.start(game, limit)
  if game.lost then return { status = "never", count = 0 } end
  if game.won then return { status = "won", count = 0, route = "" } end
  local map = deadlocks.prepare(game)
  if deadlocks.blocked(game, map) then return { status = "never", count = 0 } end
  local root = rules.ShoveyCopy(game)
  local key = classic.key(root, root)
  return { root = root, queue = { { key = key, depth = 0, order = 1, cost = 0 } }, seen = { [key] = 1 },
    status = "running", count = 1, limit = limit, map = map, terrain = estimate.prepare(root), visited = 1,
    visitLimit = math.max(rules.SHOVEY_CELLS * 4, limit * 24) }
end

local function finish(search, status, route)
  search.status, search.route = status, route
  search.root, search.queue, search.seen, search.map = nil, nil, nil, nil
  search.terrain, search.region, search.active = nil, nil, nil
end

local function edge(walker, letter)
  local backwards = { letter }
  while walker.previous do
    backwards[#backwards + 1] = walker.letter
    walker = walker.previous
  end
  return table.concat(backwards)
end

local function verify(search, node, lastEdge)
  local backwards = { lastEdge }
  while node.parent do
    backwards[#backwards + 1] = node.edge
    node = node.parent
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

-- A region holds every player position reachable without changing the board.
-- An edge records the walk and the action that changed the puzzle state.
local function beginRegion(search, node)
  local game = classic.decode(node.key, search.root)
  local actions = 5
  local plain = bit.band(game.powers, stepPowers) == 0 and game.level ~= game.finale_level
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if rules.ShoveyAnimal(game.ground[at]) or game.ground[at] == 29 then actions = 6 end
    if rules.ShoveyShooter(game.ground[at]) or game.objects[at] == 40 then plain = false end
  end
  search.seen[node.key] = 2
  search.region = { board = game, actions = actions, plain = plain, focus = estimate.focus(game, search.terrain),
    state = string.sub(node.key, 3), walkers = { { key = node.key } }, head = 1 }
  return search.region
end

local function walk(search, region, walker, letter, key)
  if search.seen[key] == 2 then return end
  region.walkers[#region.walkers + 1] = { key = key, previous = walker, letter = letter }
  search.seen[key] = 2
  search.visited = search.visited + 1
end

local function visit(search, region, walker, letter, game, actionCost)
  local key = classic.key(game, search.root)
  if string.sub(key, 3) == region.state then
    walk(search, region, walker, letter, key)
  elseif not search.seen[key] and not deadlocks.blocked(game, search.map) then
    if search.count >= search.limit then search.limited = true; return end
    search.count = search.count + 1
    local depth = search.active.depth + actionCost
    local weight = search.terrain.spare and 4 or 5
    enqueue(search.queue, { key = key, parent = search.active, edge = edge(walker, letter),
      depth = depth, order = search.count, cost = estimate.score(game, search.terrain) * weight + depth })
    search.seen[key] = 1
  end
end

local function nextNode(search)
  if search.active then return search.active end
  local node = dequeue(search.queue)
  while node and search.seen[node.key] == 2 do node = dequeue(search.queue) end
  if node then search.visited = search.visited + 1 end
  return node
end

local function stepFrom(search, region, walker, action)
  local game, letter = region.board, letters[action]
  local direction = action - 1
  local to = direction < 4 and rules.ShoveyNeighbor(game.player, direction) or -1
  if region.plain and to >= 0 and game.ground[to] == 0 and game.objects[to] == 0 and
    game.ground[game.player] ~= rules.SHOVEY_CRACKED_FLOOR then
    local facing = bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 and direction or 0
    walk(search, region, walker, letter, string.char(to, facing) .. region.state)
  else
    local nextGame = rules.ShoveyCopy(game)
    local changed = replay.action(nextGame, letter)
    if nextGame.won and not nextGame.lost then
      verify(search, search.active, edge(walker, letter))
    elseif not nextGame.lost and (changed or nextGame.direction ~= game.direction) then
      local actionCost = 1
      if region.focus and to >= 0 and not region.focus[to] and rules.ShoveyCrate(game.objects[to]) then
        actionCost = 16
      end
      visit(search, region, walker, letter, nextGame, actionCost)
    end
  end
end

function solver.step(search, budget)
  if search.status ~= "running" then return end
  for _ = 1, budget do
    local node = nextNode(search)
    if not node then finish(search, search.limited and "unknown" or "never"); return end
    search.active = node
    local region = search.region or beginRegion(search, node)
    local walker = region.walkers[region.head]
    local game = region.board
    game.player, game.direction = string.byte(walker.key, 1, 2)
    for action = 1, region.actions do
      stepFrom(search, region, walker, action)
      if search.status ~= "running" then return end
    end
    if search.visited >= search.visitLimit then finish(search, "unknown"); return end
    region.head = region.head + 1
    if region.head > #region.walkers then
      search.active, search.region = nil, nil
    end
  end
end

return solver
