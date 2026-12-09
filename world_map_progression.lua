local route = {}
local forks = {
  { entry = 18, left = 19, right = 24, merge = 28 },
  { entry = 63, left = 64, right = 71, merge = 73 },
}
local successors, prerequisites, mergeLevels = {}, {}, {}
for level = 1, 174 do
  successors[level] = { level + 1 }
end
for _, fork in ipairs(forks) do
  successors[fork.entry] = { fork.left, fork.right }
  successors[fork.right - 1] = { fork.merge }
  mergeLevels[fork.merge] = true
end
for from, outgoing in pairs(successors) do
  for _, to in ipairs(outgoing) do
    local incoming = prerequisites[to] or {}
    incoming[#incoming + 1] = from
    prerequisites[to] = incoming
  end
end

function route.successors(level, count)
  if level >= count then
    return {}
  end
  return successors[level] or { level + 1 }
end

function route.available(state, level, count)
  if level < 1 or level > count then
    return false
  end
  if level <= state.unlocked or state.completed[level] then
    return true
  end
  local incoming = prerequisites[level] or { level - 1 }
  for _, from in ipairs(incoming) do
    if state.completed[from] then
      return true
    end
  end
  return false
end

function route.choice(state, level, count)
  local countAvailable = 0
  for _, to in ipairs(route.successors(level, count)) do
    if route.available(state, to, count) and not state.completed[to] then
      countAvailable = countAvailable + 1
    end
  end
  return state.completed[level] and countAvailable > 1
end

function route.next(state, level, count)
  local pending = { level }
  local seen = { [level] = true }
  local index = 1
  while index <= #pending do
    local replay
    for _, to in ipairs(route.successors(pending[index], count)) do
      if not seen[to] and route.available(state, to, count) then
        seen[to] = true
        if not state.completed[to] then
          return to
        elseif mergeLevels[to] then
          pending[#pending + 1] = to
        else
          replay = replay or to
        end
      end
    end
    if replay then
      return replay
    end
    index = index + 1
  end
end

local labels = {}
local main, level = 1, 1
for _, fork in ipairs(forks) do
  while level <= fork.entry do
    labels[level] = tostring(main)
    main, level = main + 1, level + 1
  end
  for left = fork.left, fork.right - 1 do
    labels[left] = tostring(main) .. "-A" .. tostring(left - fork.left + 1)
  end
  for right = fork.right, fork.merge - 1 do
    labels[right] = tostring(main) .. "-B" .. tostring(right - fork.right + 1)
  end
  main, level = main + 1, fork.merge
end
while level <= 175 do
  labels[level] = tostring(main)
  main, level = main + 1, level + 1
end

function route.label(level)
  return labels[level] or tostring(level)
end

return route
