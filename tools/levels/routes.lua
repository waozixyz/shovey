-- Shorten Classic routes by replacing plain walks and removing state loops.
local rules = require("../../game/puzzle/rules")
local replay = require("../../game/puzzle/level_replay")
local data = require("./authoring")
local routes = {}

local function walk(start, target)
  local previous, actions, queue = { [start.player] = -1 }, {}, { start.player }
  local head = 1
  while head <= #queue and previous[target] == nil do
    local cell = queue[head]
    head = head + 1
    for direction = 0, 3 do
      local game = rules.ShoveyCopy(start)
      game.player = cell
      if rules.ShoveyMove(game, direction) and previous[game.player] == nil and data.sameGame(start, game, true) then
        previous[game.player], actions[game.player] = cell, tostring(direction)
        queue[#queue + 1] = game.player
      end
    end
  end
  if previous[target] == nil then return nil end
  local moves = {}
  while target ~= start.player do
    moves[#moves + 1] = actions[target]
    target = previous[target]
  end
  return string.reverse(table.concat(moves))
end

local function shortenWalks(hex, level, route)
  local game, output, at = data.game(hex, level), {}, 1
  while at <= #route and not game.won and not game.lost do
    local finish, walked = at, game
    while finish <= #route do
      local direction = tonumber(string.sub(route, finish, finish))
      if not direction then break end
      local nextGame = rules.ShoveyCopy(walked)
      rules.ShoveyMove(nextGame, direction)
      if not data.sameGame(walked, nextGame, true) then break end
      walked, finish = nextGame, finish + 1
    end
    if finish > at then
      local original = string.sub(route, at, finish - 1)
      local shorter
      if string.sub(route, finish, finish) ~= "f" then shorter = walk(game, walked.player) end
      output[#output + 1] = shorter and #shorter < #original and shorter or original
      game, at = walked, finish
    else
      local action = string.sub(route, at, at)
      replay.action(game, action)
      output[#output + 1] = action
      at = at + 1
    end
  end
  return table.concat(output)
end

-- Include facing for shots. Look up states by their exact cell bytes instead
-- of comparing every preceding position or trusting a hash collision.
local function key(game)
  local layers = { tostring(game.player), tostring(game.direction), tostring(game.powers), tostring(game.keys),
    tostring(game.won), tostring(game.lost), tostring(game.target_hit) }
  for at = 0, 239 do
    layers[#layers + 1] = string.char(game.objects[at], game.ground[at], game.tiles[at], game.light_from[at], game.decorations[at])
  end
  return table.concat(layers, "|")
end

local function cutLoops(hex, level, route)
  local game, output, keys = data.game(hex, level), {}, {}
  local first = key(game)
  local positions = { [first] = 0 }
  for letter in string.gmatch(route, ".") do
    if game.won or game.lost then break end
    replay.action(game, letter)
    local state = key(game)
    local earlier = positions[state]
    if earlier then
      for index = #output, earlier + 1, -1 do
        positions[keys[index]], keys[index], output[index] = nil, nil, nil
      end
    else
      local index = #output + 1
      output[index], keys[index], positions[state] = letter, state, index
    end
  end
  return table.concat(output)
end

function routes.shorten(hex, level, route)
  if not data.wins(hex, level, route) then return route end
  for _ = 1, 4 do
    local candidate = cutLoops(hex, level, shortenWalks(hex, level, route))
    if #candidate >= #route or not data.wins(hex, level, candidate) then break end
    route = candidate
  end
  return route
end

function routes.describe(hex, level, route)
  local game = assert(data.game(hex, level), "invalid board")
  assert(data.validRoute(route, true), "invalid route")
  local start = rules.ShoveyCopy(game)
  local moved, gates, usedColors, idleColors = {}, {}, {}, {}
  local moves, pushes, switches, doors, pickups, shots, ticks = 0, 0, 0, 0, 0, 0, 0
  local pickup = { [21] = true, [56] = true, [33] = true, [26] = true, [25] = true, [27] = true, [35] = true }
  for action in string.gmatch(route, ".") do
    if game.won or game.lost then break end
    local direction, before = tonumber(action), rules.ShoveyCopy(game)
    replay.action(game, action)
    if direction and game.player ~= before.player then moves = moves + 1 end
    if action == "f" then shots = shots + 1 end
    if action == "t" then ticks = ticks + 1 end
    local pushed = false
    for at = 0, 239 do
      if direction and game.objects[at] ~= before.objects[at] then pushed = true end
      if start.objects[at] ~= 0 and game.objects[at] ~= start.objects[at] then moved[at] = true end
      local old, nextKind = before.ground[at], game.ground[at]
      if old ~= nextKind then
        if rules.ShoveyLever(old) and rules.ShoveyLever(nextKind) then
          switches = switches + 1
          usedColors[rules.ShoveyLeverColor(old)] = true
        elseif rules.ShoveyClosedDoor(old) then
          doors = doors + 1
        elseif nextKind == 0 and pickup[old] then
          pickups = pickups + 1
        end
      end
    end
    if pushed then pushes = pushes + 1 end
    if game.player >= 0 and rules.ShoveyGateColor(game.ground[game.player]) >= 0 then gates[game.player] = true end
  end
  local active, idle, idleLevers, crossed = 0, 0, 0, 0
  for at = 0, 239 do
    if start.objects[at] ~= 0 and rules.ShoveyMovable(start.objects[at]) then
      if moved[at] then active = active + 1 else idle = idle + 1 end
    end
    local color = rules.ShoveyLeverColor(start.ground[at])
    if color >= 0 and not usedColors[color] and not idleColors[color] then
      idleColors[color], idleLevers = true, idleLevers + 1
    end
    if gates[at] then crossed = crossed + 1 end
  end
  return string.format("moves=%d pushes=%d pieces_moved=%d pieces_idle=%d lever_switches=%d lever_colors_idle=%d " ..
    "doors_opened=%d gates_crossed=%d pickups=%d shots=%d ticks=%d wins=%d",
    moves, pushes, active, idle, switches, idleLevers, doors, crossed, pickups, shots, ticks, game.won and not game.lost and 1 or 0)
end

return routes
