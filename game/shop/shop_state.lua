local json = require("../puzzle/json")
local chest = require("./daily_chest")
local coins = require("./completion_coins")
local shop = {}
local record = "shop.v1.guest"
local mask = 206
local empty = string.rep("0", 1004)
local names = { [0] = "default", "ember", "frost", "berry", "night", "crystal", "stone", "gold" }
local prices = { [0] = 0, 100, 200, 300, 0, 0, 400, 600 }
local state

local function validInt(value, maximum)
  return type(value) == "number" and value >= 0 and value <= maximum and value % 1 == 0
end

function shop.load()
  local data = love.filesystem.read(record)
  if not data and not love.filesystem.getInfo(record) then
    state = { selected = 0, owned = 0, spent = 0, packs = 0, used = 0, free = empty, loot = empty, grants = 0 }
    return true
  end
  state = nil
  if not data then
    return false
  end
  local ok, parsed = pcall(json.decode, data)
  if not ok or type(parsed) ~= "table" or parsed.version ~= 1 or parsed.owner ~= "" or
    not validInt(parsed.selected, 7) or not validInt(parsed.owned, mask) or bit.band(parsed.owned, mask) ~= parsed.owned or
    not validInt(parsed.spent, 1000000000) then
    return false
  end
  local packs, used, free, loot = 0, 0, empty, empty
  if parsed.hint_packs ~= nil then
    packs, used, free, loot = parsed.hint_packs, parsed.hint_used, parsed.hint_free, parsed.hint_loot
    if not validInt(packs, 1000000) or not validInt(used, 1000000000) or type(free) ~= "string" or
      #free ~= 1004 or string.find(free, "[^0-3]") or type(loot) ~= "string" or #loot ~= 1004 or string.find(loot, "[^01]") then
      return false
    end
  end
  local cost = packs * 30
  for id = 1, 7 do
    if bit.band(parsed.owned, bit.lshift(1, id)) ~= 0 then
      cost = cost + prices[id]
    end
  end
  if cost ~= parsed.spent then
    return false
  end
  local _, grants = string.gsub(loot, "1", "")
  state = { selected = parsed.selected, owned = parsed.owned, spent = cost,
    packs = packs, used = used, free = free, loot = loot, grants = grants }
  return true
end

local function change()
  local nextState = {}
  for key, value in pairs(state) do
    nextState[key] = value
  end
  return nextState
end

local function save(nextState)
  local data = string.format('{"version":1,"owner":"","selected":%d,"owned":%d,"spent":%d,' ..
    '"hint_packs":%d,"hint_used":%d,"hint_free":"%s","hint_loot":"%s"}',
    nextState.selected, nextState.owned, nextState.spent, nextState.packs, nextState.used, nextState.free, nextState.loot)
  if not love.filesystem.write(record, data) then
    return false
  end
  state = nextState
  return true
end

function shop.owned(id)
  return id == 0 or (state and bit.band(state.owned, bit.lshift(1, id)) ~= 0)
end

function shop.skin()
  return state and shop.owned(state.selected) and state.selected or 0
end

function shop.balance()
  local plan = chest.load()
  return state and math.max(0, (plan and plan.coins or 0) + coins.total() - state.spent) or 0
end

function shop.select(id)
  if not shop.load() or not shop.owned(id) then
    return false
  end
  local nextState = change()
  nextState.selected = id
  return save(nextState)
end

function shop.buy(id)
  local price = prices[id]
  if not shop.load() or not price or price <= 0 or shop.owned(id) or shop.balance() < price then
    return false
  end
  local nextState = change()
  nextState.owned = bit.bor(state.owned, bit.lshift(1, id))
  nextState.spent = state.spent + price
  nextState.selected = id
  return save(nextState)
end

function shop.hintBank()
  local plan = chest.load()
  return state and math.max(0, state.packs * 3 + state.grants + math.floor((plan and plan.coins or 0) / 100) - state.used) or 0
end

function shop.hintFree(level)
  return state and level >= 1 and level < 1004 and 3 - tonumber(string.sub(state.free, level + 1, level + 1)) or 0
end

function shop.hintFound(level)
  return not state or level < 1 or level >= 1004 or string.sub(state.loot, level + 1, level + 1) == "1"
end

function shop.hintReward(level)
  if not shop.load() or shop.hintFound(level) then
    return false
  end
  local nextState = change()
  nextState.loot = string.sub(state.loot, 1, level) .. "1" .. string.sub(state.loot, level + 2)
  nextState.grants = state.grants + 1
  return save(nextState)
end

function shop.hintUse(level)
  if not shop.load() or level < 1 or level >= 1004 then
    return false
  end
  local nextState = change()
  local free = shop.hintFree(level)
  if free > 0 then
    nextState.free = string.sub(state.free, 1, level) .. tostring(4 - free) .. string.sub(state.free, level + 2)
  elseif shop.hintBank() > 0 then
    nextState.used = state.used + 1
  else
    return false
  end
  return save(nextState)
end

function shop.buyHints()
  if not shop.load() or shop.balance() < 30 or state.packs >= 1000000 then
    return false
  end
  local nextState = change()
  nextState.packs = state.packs + 1
  nextState.spent = state.spent + 30
  return save(nextState)
end

shop.names, shop.prices = names, prices
return shop
