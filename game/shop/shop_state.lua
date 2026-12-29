local bits = require("./pending_marks")
local json = require("../puzzle/json")
local account = require("../profile/account")
local chest = require("./daily_chest")
local coins = require("./completion_coins")
local storage = require("./storage")
local shop = {}
local mask = 206
local paidMask = 24576
local empty = string.rep("0", 1004)
local names = { [0] = "default", "ember", "frost", "berry", "night", "crystal", "stone", "gold", "meadow", "starlight" }
local prices = { [0] = 0, 100, 200, 300, 0, 0, 400, 600 }
local paid = { [4] = { bit = 8192, units = 10000000, request = "shovey.night" },
  [5] = { bit = 16384, units = 30000000, request = "shovey.crystal" } }
local packs = { { coins = 150, units = 10000000 }, { coins = 400, units = 25000000 },
  { coins = 900, units = 50000000 } }
-- Existing three-hint purchases retain their original quantity and cost.
local hintPacks = { { count = 1, price = 12 }, { count = 5, price = 50 }, { count = 10, price = 90 } }
local state, owner, reportedSkin
local verified, bought, ready, pollAt = 0, 0, false, 0

local function record(id)
  return "shop.v1." .. (id == "" and "guest" or id)
end

local function cost(owned, packs, bundles)
  local total = packs * 30
  for index, count in ipairs(bundles) do total = total + count * hintPacks[index].price end
  for id = 1, 7 do
    if bit.band(owned, bit.lshift(1, id)) ~= 0 then
      total = total + prices[id]
    end
  end
  return total
end

local function validInt(value, maximum)
  return type(value) == "number" and value >= 0 and value <= maximum and value % 1 == 0
end

local function decode(data)
  local ok, value = pcall(json.decode, data)
  if ok and type(value) == "table" then return value end
end

-- The same reply every few seconds needs no second look.
local replies, answers = {}, {}
local function decodeReply(kind, data)
  if replies[kind] ~= data then replies[kind], answers[kind] = data, decode(data) end
  return answers[kind]
end

local function read(id)
  local data, missing = storage.read(record(id))
  if missing then
    return { selected = 0, owned = 0, spent = 0, packs = 0, bundles = { 0, 0, 0 }, used = 0, free = empty, loot = empty, grants = 0 }
  end
  local parsed = decode(data)
  if not parsed or parsed.version ~= 1 or parsed.owner ~= id or
    not validInt(parsed.selected, #names) or not validInt(parsed.owned, mask) or bit.band(parsed.owned, mask) ~= parsed.owned or
    not validInt(parsed.spent, 1000000000) then
    return nil
  end
  local legacyPacks, used, free, loot = 0, 0, empty, empty
  if parsed.hint_packs ~= nil then
    legacyPacks, used, free, loot = parsed.hint_packs, parsed.hint_used, parsed.hint_free, parsed.hint_loot
    if not validInt(legacyPacks, 1000000) or not validInt(used, 1000000000) or type(free) ~= "string" or
      #free ~= 1004 or string.find(free, "[^0-3]") or type(loot) ~= "string" or #loot ~= 1004 or string.find(loot, "[^01]") then
      return nil
    end
  end
  local bundles = parsed.hint_bundles
  if bundles == nil then bundles = { 0, 0, 0 } end
  if type(bundles) ~= "table" or #bundles ~= 3 then return nil end
  for index = 1, 3 do
    if not validInt(bundles[index], shop.bundleLimit) then return nil end
  end
  local spent = cost(parsed.owned, legacyPacks, bundles)
  if spent ~= parsed.spent then
    return nil
  end
  local _, grants = string.gsub(loot, "1", "")
  return { selected = parsed.selected, owned = parsed.owned, spent = spent,
    packs = legacyPacks, bundles = bundles, used = used, free = free, loot = loot, grants = grants }
end

local function bind()
  local current = account.owner()
  if current ~= owner then
    owner, reportedSkin = current, nil
    state = current and read(current)
    verified, bought, ready, pollAt = 0, 0, false, 0
  end
  return owner
end

function shop.load()
  local previous = owner
  local current = bind()
  if previous == current then state = current and read(current) end
  return state ~= nil
end

local function status(current)
  local answer = decodeReply("shop", account.shop("status"))
  account.check()
  if bind() ~= current then return false end
  ready = answer and answer.owner == current and answer.status == "done" and answer.connected == true and
    validInt(answer.shovey_owned, paidMask) and bit.band(answer.shovey_owned, paidMask) == answer.shovey_owned and
    validInt(answer.shovey_coins, 1000000000)
  verified, bought = ready and answer.shovey_owned or 0, ready and answer.shovey_coins or 0
  return ready == true
end

function shop.pump(now)
  local current = bind()
  if not current or now < pollAt then return end
  if not state then state = read(current) end
  pollAt = now + 5
  if current ~= "" then status(current) end
  return true
end

function shop.canPurchase()
  local current = bind()
  return current ~= nil and current ~= "" and ready == true
end

local function purchase(request, entitlement)
  local current = bind()
  if not current or current == "" or not status(current) then return false end
  if entitlement and bit.band(verified, entitlement) ~= 0 then return false end
  local reply = decode(account.shop(request))
  account.pump()
  if bind() ~= current then return false end
  ready, pollAt = false, 0
  return reply and reply.owner == current and (reply.status == "pending" or reply.status == "done") or false
end

function shop.dewBalance()
  local current = bind()
  if not current or current == "" then return nil end
  local reply = decodeReply("dew", account.dew("balance"))
  account.check()
  if bind() == current and reply and validInt(reply.units, 9000000000000000) then return reply.units end
end

function shop.dewText(units)
  if units == nil then return "0" end
  local whole, fraction = math.floor(units / 1000000), units % 1000000
  if fraction == 0 then return tostring(whole) end
  return string.gsub(string.format("%d.%06d", whole, fraction), "0+$", "")
end

local function change()
  local nextState = {}
  for key, value in pairs(state) do
    nextState[key] = value
  end
  return nextState
end

function shop.encode(id, nextState)
  return string.format('{"version":1,"owner":"%s","selected":%d,"owned":%d,"spent":%d,' ..
    '"hint_packs":%d,"hint_used":%d,"hint_free":"%s","hint_loot":"%s","hint_bundles":[%d,%d,%d]}',
    id, nextState.selected, nextState.owned, nextState.spent, nextState.packs, nextState.used, nextState.free, nextState.loot,
    nextState.bundles[1], nextState.bundles[2], nextState.bundles[3])
end

local function store(id, nextState)
  local data = shop.encode(id, nextState)
  local name = record(id)
  local previous, missing = storage.read(name)
  if not previous and not missing then return false end
  local durable, staged = storage.write(name, data)
  if not durable then
    if staged and not storage.restore(name, previous) and id == owner then state = nil end
    return false
  end
  if id == owner then state = nextState end
  return true
end

local function save(nextState)
  return store(owner, nextState)
end

-- One owner's wardrobe and hints, for joining the same wallet across devices
-- and identities. Writing recomputes what the skins and hint packs cost.
function shop.read(id)
  return read(id)
end

function shop.write(id, value)
  local _, grants = string.gsub(value.loot, "1", "")
  return store(id, { selected = value.selected, owned = value.owned, spent = cost(value.owned, value.packs, value.bundles),
    packs = value.packs, bundles = value.bundles, used = value.used, free = value.free, loot = value.loot, grants = grants })
end

function shop.clear(id)
  local name = record(id)
  local _, missing = storage.read(name)
  if not missing and not storage.restore(name, nil) then return false end
  if id == owner then state = read(id) end
  return true
end

function shop.cost(value)
  return cost(value.owned, value.packs, value.bundles)
end

function shop.ownedFor(id, plan)
  bind()
  if id == 0 then return true end
  if not names[id] then return false end
  if id > 7 then
    return state ~= nil and plan ~= nil and id <= 7 + plan.cycles
  end
  if paid[id] then return bit.band(verified, paid[id].bit) ~= 0 end
  return state ~= nil and bit.band(state.owned, bit.lshift(1, id)) ~= 0
end

function shop.owned(id)
  return shop.ownedFor(id, names[id] and id > 7 and chest.load() or nil)
end

local function selected(current, localOnly, plan)
  local skin = state and shop.ownedFor(state.selected, plan) and state.selected or 0
  if not localOnly and current and current ~= "" and skin ~= reportedSkin then
    local reply = decodeReply("skin", account.leaderboard("skin " .. skin))
    account.check()
    if bind() ~= current then return 0 end
    if reply and reply.status == "saved" then reportedSkin = skin end
  end
  return skin
end

function shop.skin(localOnly)
  local current = bind()
  return selected(current, localOnly, state and state.selected > 7 and chest.load() or nil)
end

function shop.purchasedCoins(id)
  if id == owner and ready then return bought end
end

local function balance(current, plan)
  return state and math.max(0, (plan and plan.coins or 0) + coins.total(current) + bought - state.spent) or 0
end

function shop.balance()
  return balance(bind(), chest.load())
end

-- One fresh local chest read per draw, even with a login skin selected.
-- Skin reports run on wallet refresh, including the periodic background poll.
function shop.display(localOnly)
  local current = bind()
  local plan = chest.load()
  local skin = selected(current, localOnly, plan)
  -- Reporting a skin can pump a profile change. Discard the old chest too.
  if current ~= owner then
    current, plan = owner, chest.load()
    skin = selected(current, true, plan)
  end
  return balance(current, plan), skin, plan
end

function shop.select(id)
  if not shop.load() or not shop.owned(id) then
    return false
  end
  if state.selected == id then return true end
  local nextState = change()
  nextState.selected = id
  return save(nextState)
end

function shop.buy(id)
  local price = prices[id]
  if not shop.load() or not price or id == 0 or shop.owned(id) then return false end
  if paid[id] then return purchase(paid[id].request, paid[id].bit) end
  if shop.balance() < price then
    return false
  end
  local nextState = change()
  nextState.owned = bit.bor(state.owned, bit.lshift(1, id))
  nextState.spent = state.spent + price
  nextState.selected = id
  return save(nextState)
end

function shop.buyCoins(pack)
  return packs[pack] ~= nil and purchase("shovey-coins:" .. pack)
end

function shop.hintBankFor(plan)
  bind()
  if not state then return 0 end
  local hints = state.packs * 3 + state.grants + (plan and plan.hints or 0)
  for index, count in ipairs(state.bundles) do hints = hints + count * hintPacks[index].count end
  return math.max(0, hints - state.used)
end

function shop.hintBank()
  return shop.hintBankFor(chest.load())
end

function shop.hintFree(level)
  bind()
  return state and level >= 1 and level < 1004 and 3 - tonumber(string.sub(state.free, level + 1, level + 1)) or 0
end

-- Wallet writes and profile switches replace state. Chest rewards can
-- change in place, so compare their quantity separately.
local countedState, countedLevel, countedChest, count
function shop.hintCount(level, plan)
  bind()
  if not state then return 0 end
  local hints = plan and plan.hints or 0
  if state ~= countedState or level ~= countedLevel or hints ~= countedChest then
    count = shop.hintFree(level) + shop.hintBankFor(plan)
    countedState, countedLevel, countedChest = state, level, hints
  end
  return count
end

function shop.hintFound(level)
  bind()
  return not state or level < 1 or level >= 1004 or string.sub(state.loot, level + 1, level + 1) == "1"
end

local function recoverLoot(id, extra)
  local value = read(id)
  if not value then return false end
  local loot = bits.combine(value.loot, extra)
  if loot == value.loot then return true, false end
  value.loot = loot
  return shop.write(id, value), true
end

function shop.recoverHints(id)
  return bits.recover(record(id), #empty, recoverLoot, id)
end

-- nil means the pickup needs a retry. A previously collected hint is final.
function shop.hintReward(level, id)
  if id == nil then id = account.owner() end
  if id == nil or level < 1 or level > 1003 then return false end
  local value = read(id)
  if value then
    if id == owner then state = value end
    if value.loot:sub(level + 1, level + 1) == "1" then return false end
    value.loot = value.loot:sub(1, level) .. "1" .. value.loot:sub(level + 2)
    value.grants = value.grants + 1
    if store(id, value) then return true end
  end
  bits.defer(record(id), #empty, level + 1)
  return nil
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

function shop.buyHints(index)
  local pack = hintPacks[index]
  if not pack or not shop.load() or shop.balance() < pack.price or state.bundles[index] >= shop.bundleLimit then return false end
  local nextState = change()
  nextState.bundles = { state.bundles[1], state.bundles[2], state.bundles[3] }
  nextState.bundles[index] = nextState.bundles[index] + 1
  nextState.spent = state.spent + pack.price
  return save(nextState)
end

shop.hintPacks, shop.bundleLimit = hintPacks, 1365
shop.names, shop.prices, shop.paid, shop.packs, shop.coinSkins = names, prices, paid, packs, mask
return shop
