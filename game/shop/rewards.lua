local rewards = {}
local index = { chest = 1, campaign = 2 }

local function flag(reward, name)
  return "reward." .. reward .. "." .. name
end

function rewards.load()
  local value = love.filesystem.read("rewards") or ""
  local legacy = string.match(value, "^r1:([012][012])$") or "00"
  local states = {}
  for reward, at in pairs(index) do
    local state = tonumber(string.sub(legacy, at, at))
    if love.filesystem.read(flag(reward, "claimed")) == "1" then
      state = 2
    elseif love.filesystem.read(flag(reward, "opened")) == "1" then
      state = math.max(state, 1)
    end
    states[reward] = state
  end
  return states
end

function rewards.earn(states, reward)
  if states[reward] > 0 then return 0 end
  if not love.filesystem.write(flag(reward, "opened"), "1") then return -1 end
  states[reward] = 1
  love.filesystem.write("rewards", "r1:" .. states.chest .. states.campaign)
  return 1
end

return rewards
