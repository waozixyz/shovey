local layout = require("./world_map_layout")
local graph = require("./world_map_graph")
local camera = {}

local function arm(fork, level)
  if level >= fork.left and level < fork.right then return 1 end
  if level >= fork.right and level < fork.merge then return 2 end
end

local function remember(cursor, link)
  for index, fork in ipairs(graph.forks) do
    cursor.branches[index] = arm(fork, link[1]) or arm(fork, link[2]) or cursor.branches[index]
  end
end

local function choose(cursor, node, forward, pointer, wide, count)
  local fork, branch
  for index, candidate in ipairs(graph.forks) do
    if node == (forward and candidate.entry or candidate.merge) then
      fork, branch = candidate, cursor.branches[index] or 1
      if forward and pointer ~= 0 then
        local left = layout.position(fork.left, wide, 1)
        local right = layout.position(fork.right, wide, 1)
        branch = (pointer < 0) == (left <= right) and 1 or 2
      end
      break
    end
  end
  local first
  for index, link in ipairs(layout.data().graph.edges) do
    if link[1] <= count and link[2] <= count and node == (forward and link[1] or link[2]) then
      first = first or index
      if not fork or arm(fork, forward and link[2] or link[1]) == branch then return index end
    end
  end
  return first
end

function camera.point(cursor, wide, scale)
  local sample = cursor.t * 32
  local left = math.min(32, math.floor(sample))
  local x, y = layout.rail(cursor.edge, left + 1, wide, scale)
  if left == 32 or sample == left then return x, y end
  local nextX, nextY = layout.rail(cursor.edge, left + 2, wide, scale)
  return x + (nextX - x) * (sample - left), y + (nextY - y) * (sample - left)
end

local function length(edge, wide, scale)
  local distance = 0
  local x, y = layout.rail(edge, 1, wide, scale)
  for sample = 2, 33 do
    local nextX, nextY = layout.rail(edge, sample, wide, scale)
    distance = distance + math.sqrt((nextX - x) ^ 2 + (nextY - y) ^ 2)
    x, y = nextX, nextY
  end
  return distance
end

function camera.move(cursor, level, count, wide, scale, distance, pointer)
  if count < 2 or distance == 0 then return end
  count = math.min(count, graph.count)
  if not cursor.edge then
    local node = math.min(level, count)
    cursor.edge, cursor.t = choose(cursor, node, true, pointer, wide, count), 0
    if not cursor.edge then cursor.edge, cursor.t = choose(cursor, node, false, 0, wide, count), 1 end
  end
  local links = layout.data().graph.edges
  local forward, remaining = distance > 0, math.abs(distance)
  local sign = forward and 1 or -1
  if cursor.past ~= 0 then
    if cursor.past * sign > 0 then cursor.past = cursor.past + distance; return end
    local reversal = math.min(remaining, math.abs(cursor.past))
    cursor.past, remaining = cursor.past + sign * reversal, remaining - reversal
  end
  if forward and cursor.t == 0 and pointer ~= 0 then
    cursor.edge = choose(cursor, links[cursor.edge][1], true, pointer, wide, count) or cursor.edge
  end
  for _ = 1, count do
    if remaining <= 0 then return end
    local edge = links[cursor.edge]
    remember(cursor, edge)
    local span = length(cursor.edge, wide, scale)
    local endpoint = forward and 1 or 0
    local available = math.abs(endpoint - cursor.t) * span
    if remaining < available then
      cursor.t = cursor.t + sign * remaining / span
      return
    end
    remaining = remaining - available
    local nextEdge = choose(cursor, forward and edge[2] or edge[1], forward, pointer, wide, count)
    if not nextEdge then
      cursor.t, cursor.past = endpoint, sign * remaining
      return
    end
    cursor.edge, cursor.t = nextEdge, 1 - endpoint
  end
end

return camera
