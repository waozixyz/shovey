local shared = require("../profile/shared_progress")
local account = require("../profile/account")
local codec = require("../editor/codec")
local chest = require("./daily_chest")
local coins = require("./completion_coins")
local carried = require("./carried_coins")
local shop = require("./shop_state")
local storage = require("./storage")
local records = {}

-- Every coin event of an account is a mark in a record that only grows. The
-- account's devices merge to the union, so none of them loses what another
-- one earned or what it knew before signing in. The files of the wallet stay
-- the working copy and are never lowered by a merge.
local LEVELS = "shovey.coins.levels" -- mark n: the coin of level 3n
local EXTRA = "shovey.coins.extra" -- 1..2048 chest coins without a known day, 2049..4095 carried coins, in fives
local SHOP = "shovey.coins.shop" -- 1..7 skins, 9..1032 hint packs, 1033..4095 banked hints used
local HINTS = "shovey.coins.hints" -- 1..3009 free hints used per level, 3010..4012 the hint found on a level
local CHEST = "shovey.coins.chest." -- one record per 512 days; eight marks a day name the claimed prize
local FIRST_WINDOW = 39
local JOINING = "coins.guest.joining"
local HISTORY = 200

local function ones(marks, first, last)
  local _, count = string.gsub(string.sub(marks, first or 1, last or #marks), "1", "")
  return count
end

local function padded(marks, length)
  return marks .. string.rep("0", math.max(0, length - #marks))
end

local function unite(left, right)
  if left == right then return left end
  local marks = {}
  for index = 1, math.max(#left, #right) do
    marks[index] = (string.sub(left, index, index) == "1" or string.sub(right, index, index) == "1") and "1" or "0"
  end
  return table.concat(marks)
end

local function sessions(state)
  local all = { state.levels, state.extra, state.shop, state.hints }
  for _, session in pairs(state.chest) do all[#all + 1] = session end
  return all
end

function records.new(host)
  return { host = host, chest = {}, noted = {}, at = 0,
    levels = shared.new(LEVELS, host), extra = shared.new(EXTRA, host),
    shop = shared.new(SHOP, host), hints = shared.new(HINTS, host) }
end

-- The claimed days of every chest record with their prizes.
local function claims(state)
  local known = { days = {}, count = 0, coins = 0, last = -1, week = 0 }
  for window, session in pairs(state.chest) do
    local marks = session.record.completed
    local at = string.find(marks, "1")
    while at do
      local day, week = window * 512 + math.floor((at - 1) / 8), (at - 1) % 8 + 1
      if week <= 7 then
        if not known.days[day] then known.count = known.count + 1 end
        known.days[day] = math.max(known.days[day] or 0, week)
      end
      at = string.find(marks, "1", at + 1)
    end
  end
  for day, week in pairs(known.days) do
    known.coins = known.coins + chest.prizes[week]
    if day > known.last then known.last, known.week = day, week end
  end
  return known
end

local function mergeLevels(state, owner)
  local marks = coins.marks(owner)
  if not marks then return false end
  local known = padded(string.sub(state.levels.record.completed, 1, #marks), #marks)
  if marks == known then return false end
  local all = unite(marks, known)
  if all ~= known and not shared.add(state.levels, marks) then return false end
  return all ~= marks and coins.write(owner, all)
end

local function mergeChest(state, owner)
  local plan = chest.read(owner)
  if not plan then return false end
  local known = claims(state)
  local lump = ones(state.extra.record.completed, 1, 2048)
  local session = state.chest[math.floor(plan.last / 512)]
  if plan.last >= 0 and session and not known.days[plan.last] then
    if not shared.add(session, string.rep("0", plan.last % 512 * 8 + plan.week - 1) .. "1") then return false end
    known.days[plan.last], known.count = plan.week, known.count + 1
    known.coins = known.coins + chest.prizes[plan.week]
    if plan.last > known.last then known.last, known.week = plan.last, plan.week end
  end
  if plan.coins > known.coins + lump * 5 then
    -- Coins this device holds without a recorded day: earlier claims, or a guest's chest.
    lump = math.min(2048, lump + math.ceil((plan.coins - known.coins - lump * 5) / 5))
    if not shared.add(state.extra, string.rep("1", lump)) then return false end
  end
  local total = known.coins + lump * 5
  if total <= plan.coins and known.last <= plan.last then return false end
  local last, week = known.last, known.week
  if plan.last > last then last, week = plan.last, plan.week end
  if last < 0 then last, week = 0, 1 end
  total = math.max(total, plan.coins)
  local days = math.min(65535, math.max(known.count, math.ceil(total / 100), 1))
  return chest.write(owner, { days = days, last = last, week = week, coins = total })
end

local function mergeShop(state, owner)
  local own = shop.read(owner)
  if not own then return false end
  local seen = state.seen
  if seen and seen.owner == owner and seen.shop == state.shop.record and seen.hints == state.hints.record and
      seen.owned == own.owned and seen.packs == own.packs and seen.used == own.used and
      seen.free == own.free and seen.loot == own.loot then
    return false
  end
  local skins, free = {}, {}
  for id = 1, 7 do
    skins[id] = bit.band(own.owned, bit.lshift(1, id)) ~= 0 and "1" or "0"
  end
  for level = 1, 1003 do
    local count = tonumber(string.sub(own.free, level + 1, level + 1))
    free[level] = string.rep("1", count) .. string.rep("0", 3 - count)
  end
  local packs, used = math.min(own.packs, 1024), math.min(own.used, 3063)
  local bought = table.concat(skins) .. "0" .. string.rep("1", packs) .. string.rep("0", 1024 - packs) ..
    string.rep("1", used)
  local found = table.concat(free) .. string.sub(own.loot, 2, 1004)
  if not shared.add(state.shop, bought) or not shared.add(state.hints, found) then return false end
  bought, found = padded(state.shop.record.completed, 4095), padded(state.hints.record.completed, 4012)
  local merged = { selected = own.selected, owned = 0, free = { string.sub(own.free, 1, 1) } }
  for id = 1, 7 do
    if string.sub(bought, id, id) == "1" then merged.owned = merged.owned + bit.lshift(1, id) end
  end
  merged.owned = bit.band(merged.owned, shop.coinSkins)
  merged.packs = math.max(own.packs, ones(bought, 9, 1032))
  merged.used = math.max(own.used, ones(bought, 1033, 4095))
  for level = 1, 1003 do
    merged.free[level + 1] = tostring(ones(found, level * 3 - 2, level * 3))
  end
  merged.free = table.concat(merged.free)
  merged.loot = string.sub(own.loot, 1, 1) .. string.sub(found, 3010, 4012)
  local changed = merged.owned ~= own.owned or merged.packs ~= own.packs or merged.used ~= own.used or
    merged.free ~= own.free or merged.loot ~= own.loot
  if changed and not shop.write(owner, merged) then return false end
  state.seen = { owner = owner, shop = state.shop.record, hints = state.hints.record, owned = merged.owned,
    packs = merged.packs, used = merged.used, free = merged.free, loot = merged.loot }
  return changed
end

local function mergeCarried(state, owner)
  local amount = carried.total(owner)
  if not amount then return false end
  local known = ones(padded(state.extra.record.completed, 4095), 2049, 4095) * 5
  if amount > known and
      not shared.add(state.extra, string.rep("0", 2048) .. string.rep("1", math.min(2047, amount / 5))) then
    return false
  end
  return known > amount and carried.write(owner, known)
end

local function finish(target)
  local owner = target.owner
  if not coins.write(owner, target.marks) or
      not chest.write(owner, { days = target.days, last = target.last, week = target.week, coins = target.coins }) or
      not shop.write(owner, target) or not carried.write(owner, target.carried) then
    return false
  end
  if not coins.clear("") or not chest.clear("") or not shop.clear("") then return false end
  return storage.restore(JOINING, nil)
end

-- Completes a joining that was written down before the device stopped.
local function resume()
  local text, missing = storage.read(JOINING)
  if missing then return nil end
  local target = text and codec.read(text)
  if not target or type(target.owner) ~= "string" or type(target.marks) ~= "string" or
      type(target.free) ~= "string" or type(target.loot) ~= "string" or type(target.coins) ~= "number" or
      type(target.carried) ~= "number" then
    return false
  end
  return finish(target)
end

-- A guest wallet joins the account that signs in on its device. Levels and
-- skins both hold count once; the account keeps the balance of both wallets.
local function join(owner)
  local marks, plan, own = coins.marks(""), chest.read(""), shop.read("")
  if not marks or not plan or not own then return false end
  if ones(marks) == 0 and plan.days == 0 and own.owned == 0 and own.packs == 0 and own.used == 0 and
      ones(own.loot) == 0 then
    return false
  end
  local mine, saved, wallet, kept = coins.marks(owner), chest.read(owner), shop.read(owner), carried.total(owner)
  if not mine or not saved or not wallet or not kept then return false end
  local bank = wallet.packs * 3 + wallet.grants + math.floor(saved.coins / 100) - wallet.used
  local before = saved.coins + ones(mine) * coins.AMOUNT + kept - wallet.spent +
    math.max(0, plan.coins + ones(marks) * coins.AMOUNT - own.spent)
  local target = { owner = owner, marks = unite(mine, marks),
    days = math.min(65535, saved.days + plan.days), last = saved.last, week = saved.week,
    coins = saved.coins + plan.coins, selected = wallet.selected, owned = bit.bor(wallet.owned, own.owned),
    packs = math.min(1000000, wallet.packs + own.packs), used = wallet.used + own.used,
    free = wallet.free, loot = unite(wallet.loot, own.loot) }
  if plan.last > saved.last or (plan.last == saved.last and plan.week > saved.week) then
    target.last, target.week = plan.last, plan.week
  end
  local hints = target.packs * 3 + ones(target.loot) + math.floor(target.coins / 100) - target.used
  if hints < bank then target.used = math.max(wallet.used, target.used - (bank - hints)) end
  local after = target.coins + ones(target.marks) * coins.AMOUNT + kept - shop.cost(target)
  target.carried = kept + math.max(0, before - after)
  if not storage.write(JOINING, codec.encode(target)) then return false end
  return finish(target)
end

-- A short history on this device: when each part of the balance changed and why.
local function note(state, owner, cause)
  local plan, marks, own, kept = chest.read(owner), coins.marks(owner), shop.read(owner), carried.total(owner)
  if not plan or not marks or not own or not kept then return end
  local parts = string.format("chest=%d levels=%d carried=%d spent=%d", plan.coins,
    ones(marks) * coins.AMOUNT, kept, own.spent)
  local name = "coins.history.v1." .. (owner == "" and "guest" or owner)
  if state.noted[owner] == nil then
    local text, missing = storage.read(name)
    if not text and not missing then return end
    state.history = text or ""
    state.noted[owner] = string.match(state.history, "(chest=%d+ levels=%d+ carried=%d+ spent=%d+)\n$") or ""
    state.historyOwner = owner
  end
  if parts == state.noted[owner] then return end
  if state.historyOwner ~= owner then
    local text, missing = storage.read(name)
    if not text and not missing then return end
    state.history, state.historyOwner = text or "", owner
  end
  local lines = {}
  for line in string.gmatch(state.history, "[^\n]+") do lines[#lines + 1] = line end
  lines[#lines + 1] = string.format("%d %s %s", os.time(), cause, parts)
  local recent = {}
  for index = math.max(1, #lines - HISTORY + 1), #lines do recent[#recent + 1] = lines[index] end
  local text = table.concat(recent, "\n") .. "\n"
  if storage.write(name, text) then state.history, state.noted[owner] = text, parts end
end

-- Returns true when the wallet files of the current owner changed.
function records.pump(state, now, playing)
  local owner = account.owner()
  if owner == nil or playing or now < state.at then return false end
  state.at = now + 1
  if owner == "" then
    note(state, owner, "play")
    return false
  end
  local resumed = resume()
  if resumed == false then return false end
  local joined = resumed or join(owner)
  for window = FIRST_WINDOW, math.floor(chest.today() / 512) do
    state.chest[window] = state.chest[window] or shared.new(CHEST .. window, state.host)
  end
  local ready = true
  for _, session in ipairs(sessions(state)) do
    shared.pump(session, now, false, false)
    if not session.bound or session.owner ~= owner then ready = false end
  end
  local pulled = false
  if ready then
    if mergeLevels(state, owner) then pulled = true end
    if mergeChest(state, owner) then pulled = true end
    if mergeShop(state, owner) then pulled = true end
    if mergeCarried(state, owner) then pulled = true end
  end
  note(state, owner, joined and "guest" or pulled and "sync" or "play")
  return joined or pulled
end

return records
