local shared = require("../profile/shared_progress")
local account = require("../profile/account")
local chest = require("./daily_chest")
local coins = require("./completion_coins")
local shop = require("./shop_state")
local storage = require("./storage")
local records = { guestMarker = "earned.shovey.guest-adopted.v1" }

-- Every coin event of an account is a mark in a record that only grows. The
-- account's devices compare their records and keep the union: a level pays
-- once and a login day pays once, whichever device claimed it. Nothing is
-- ever added on top, and a wallet without an account stays on its device.
local LEVELS = "shovey.wallet.levels" -- mark n: the coin of level 3n
local SHOP = "shovey.wallet.shop" -- 1..7 skins, 9..1032 hint packs, 1033..4095 banked hints used
local HINTS = "shovey.wallet.hints" -- 1..3009 free hints used per level, 3010..4012 the hint found on a level
-- One chest record holds 500 days of eight marks: marks 1..7 name the prize
-- of the claimed day. Mark 8 says the day was claimed before days were
-- recorded, so its prize is already part of the earlier total.
local CHEST = "shovey.wallet.chest."
local BEFORE = "shovey.wallet.chest.before" -- that earlier total, in fives; devices keep the largest
-- Keep mission dates distinct from old chest coins, which implicitly gave
-- hints. Seven marks per date encode the slot earned on that device.
local LOGINS = "shovey.wallet.login."
local BUNDLES = "shovey.wallet.hint-packs" -- one counter per quantity, independent of old three-packs
local DAYS, FIRST_WINDOW = 500, 40
local history = require("./coin_history")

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
  local all = { state.levels, state.before, state.shop, state.hints, state.bundles }
  for _, session in pairs(state.chest) do all[#all + 1] = session end
  for _, session in pairs(state.logins) do all[#all + 1] = session end
  return all
end
records.sessions = sessions

function records.new(host)
  return { host = host, chest = {}, logins = {}, at = 0, bundles = shared.new(BUNDLES, host),
    levels = shared.new(LEVELS, host), before = shared.new(BEFORE, host),
    shop = shared.new(SHOP, host), hints = shared.new(HINTS, host) }
end

-- The claimed days of every chest record with the prizes they still pay.
local function claims(state)
  local known = { days = {}, earlier = {}, count = 0, coins = 0, last = -1, week = 0 }
  for window, session in pairs(state.chest) do
    local marks = session.record.completed
    local at = string.find(marks, "1")
    while at do
      local day, slot = window * DAYS + math.floor((at - 1) / 8), (at - 1) % 8 + 1
      if slot == 8 then
        known.earlier[day] = true
        known.days[day] = known.days[day] or 0
      else
        known.days[day] = math.max(known.days[day] or 0, slot)
      end
      at = string.find(marks, "1", at + 1)
    end
  end
  for day, week in pairs(known.days) do
    known.count = known.count + 1
    if week > 0 and not known.earlier[day] then known.coins = known.coins + chest.prizes[week] end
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

local function imported(owner)
  return "coins.records.v1." .. owner
end

-- The chest file of an account follows its records. What this device claimed
-- before days were recorded is handed over once as a total. Devices cannot
-- tell those days apart, so they keep the largest total instead of adding.
local function mergeLegacy(state, owner, plan)
  local session = state.chest[math.floor(plan.last / DAYS)]
  if plan.last >= 0 and not session then return false end
  local marker, fresh = storage.read(imported(owner))
  if not marker and not fresh then return nil end
  local known = claims(state)
  if session then
    local at, marks = plan.last % DAYS * 8, ""
    if (known.days[plan.last] or 0) < plan.week then marks = string.rep("0", at + plan.week - 1) .. "1" end
    if fresh and not known.earlier[plan.last] then marks = padded(marks, at + 7) .. "1" end
    if marks ~= "" then
      if not shared.add(session, marks) then return false end
      known = claims(state)
    end
  end
  local earlier = ones(state.before.record.completed)
  if fresh then
    local units = math.min(4095, math.ceil(plan.coins / 5))
    if units > earlier then
      if not shared.add(state.before, string.rep("1", units)) then return false end
      earlier = units
    end
    if not storage.write(imported(owner), "1") then return false end
  end
  local total = known.coins + earlier * 5
  if total < 20 or total < plan.coins then return plan, known.days end
  local last, week = known.last, known.week
  if plan.last == last and week == 0 then week = plan.week end
  if last < 0 then last = 0 end
  if week == 0 then week = 1 end
  local days = math.min(65535, math.floor(total / 20), math.max(plan.days, known.count, math.ceil(total / 100)))
  if plan.coins == total and plan.last == last and plan.week == week and plan.days == days then return plan, known.days end
  return { days = days, last = last, week = week, coins = total }, known.days
end

-- Publish every missing day, including claims made while the account was
-- offline. A delayed write or a repeated join adds the same marks again.
local function publishLogins(state, logins)
  local pending = {}
  for day, slot in pairs(logins) do
    local window = math.floor(day / DAYS)
    local session = state.logins[window]
    if not session or not session.durable then return false end
    local at = day % DAYS * 7 + slot
    if string.sub(session.record.completed, at, at) ~= "1" then
      pending[window] = pending[window] or {}
      local entries = pending[window]
      entries[#entries + 1] = at
    end
  end
  for window, entries in pairs(pending) do
    table.sort(entries)
    local parts, previous = {}, 0
    for index, at in ipairs(entries) do
      parts[index] = string.rep("0", at - previous - 1) .. "1"
      previous = at
    end
    if not shared.add(state.logins[window], table.concat(parts)) then return false end
  end
  return true
end

local function mergeChest(state, owner)
  local plan = chest.read(owner)
  if not plan then return nil end
  local base, oldDays = mergeLegacy(state, owner, plan.legacy)
  if not base or not publishLogins(state, plan.logins) then return nil end
  local logins = {}
  for window, session in pairs(state.logins) do
    local marks = session.record.completed
    local at = string.find(marks, "1")
    while at and at <= DAYS * 7 do
      local day = window * DAYS + math.floor((at - 1) / 7)
      -- One payout per date. Keep an existing legacy claim, otherwise the
      -- highest slot reached across the player's devices wins.
      if not oldDays[day] and day ~= base.last then logins[day] = (at - 1) % 7 + 1 end
      at = string.find(marks, "1", at + 1)
    end
  end
  local changed = base ~= plan.legacy
  for day, slot in pairs(logins) do if plan.logins[day] ~= slot then changed = true end end
  for day in pairs(plan.logins) do if not logins[day] then changed = true end end
  if changed and not chest.write(owner, { legacy = base, logins = logins }) then return nil end
  return changed
end

local function publishBundles(state, bundles)
  local marks = {}
  for index, count in ipairs(bundles) do
    marks[index] = padded(string.rep("1", count), shop.bundleLimit)
  end
  return shared.add(state.bundles, table.concat(marks))
end

local emptyHints = string.rep("0", 1004)
local function blankShop(own)
  return own.owned == 0 and own.spent == 0 and own.used == 0 and
    own.free == emptyHints and own.loot == emptyHints
end

-- Each level has three free uses. Preserve the reserved first character
-- of the local save and count every bit, even in non-prefix remote marks.
local freeMarks = { ["1"] = "100", ["2"] = "110", ["3"] = "111" }
local freeCounts = { ["001"] = "1", ["010"] = "1", ["100"] = "1", ["011"] = "2",
  ["101"] = "2", ["110"] = "2", ["111"] = "3" }
local function hintMarks(free)
  local out, start = {}, 2
  while true do
    local at = free:find("[1-3]", start)
    if not at then break end
    out[#out + 1] = string.rep("0", (at - start) * 3)
    out[#out + 1] = freeMarks[free:sub(at, at)]
    start = at + 1
  end
  out[#out + 1] = string.rep("0", (1005 - start) * 3)
  return table.concat(out)
end

local function hintCounts(free, found)
  local out, start = { free:sub(1, 1) }, 1
  while true do
    local at = found:find("1", start, true)
    if not at or at > 3009 then break end
    local skip = math.floor((at - start) / 3)
    start = start + skip * 3
    out[#out + 1] = string.rep("0", skip)
    out[#out + 1] = freeCounts[found:sub(start, start + 2)]
    start = start + 3
  end
  out[#out + 1] = string.rep("0", (3010 - start) / 3)
  return table.concat(out)
end

local function publishShop(state, own)
  if blankShop(own) then return true end
  if not publishBundles(state, own.bundles) then return false end
  local skins = {}
  for id = 1, 7 do
    skins[id] = bit.band(own.owned, bit.lshift(1, id)) ~= 0 and "1" or "0"
  end
  local packs, used = math.min(own.packs, 1024), math.min(own.used, 3063)
  local bought = table.concat(skins) .. "0" .. string.rep("1", packs) .. string.rep("0", 1024 - packs) ..
    string.rep("1", used)
  local found = hintMarks(own.free) .. string.sub(own.loot, 2, 1004)
  return shared.add(state.shop, bought) and shared.add(state.hints, found)
end

-- A sign-in can beat the next wallet pump. Include the last committed
-- changes even if the temporary account never published their marks.
function records.join(state, previous)
  if not coins.recover(previous) or not shop.recoverHints(previous) then return false end
  local plan, own, marks = chest.read(previous), shop.read(previous), coins.marks(previous)
  return plan and own and marks and publishLogins(state, plan.logins) and
    shared.add(state.levels, marks) and publishShop(state, own) and
    mergeChest(state, state.levels.owner) ~= nil
end

local function mergeShop(state, owner)
  local own = shop.read(owner)
  if not own then return false end
  -- No hint counts to expand or reconstruct for a fresh profile.
  if state.shop.record.completed == "" and state.hints.record.completed == "" and
      state.bundles.record.completed == "" and blankShop(own) then return false end
  local seen = state.seen
  if seen and seen.owner == owner and seen.shop == state.shop.record and seen.hints == state.hints.record and
      seen.bundles == state.bundles.record and seen.counts == table.concat(own.bundles, ",") and
      seen.owned == own.owned and seen.packs == own.packs and seen.used == own.used and
      seen.free == own.free and seen.loot == own.loot then
    return false
  end
  if not publishShop(state, own) then return false end
  local bought, found = padded(state.shop.record.completed, 4095), padded(state.hints.record.completed, 4012)
  local merged = { selected = own.selected, owned = 0, bundles = {}, free = hintCounts(own.free, found) }
  for id = 1, 7 do
    if string.sub(bought, id, id) == "1" then merged.owned = merged.owned + bit.lshift(1, id) end
  end
  merged.owned = bit.band(merged.owned, shop.coinSkins)
  for index = 1, #shop.hintPacks do
    merged.bundles[index] = ones(state.bundles.record.completed, (index - 1) * shop.bundleLimit + 1, index * shop.bundleLimit)
  end
  merged.packs = math.max(own.packs, ones(bought, 9, 1032))
  merged.used = math.max(own.used, ones(bought, 1033, 4095))
  merged.loot = string.sub(own.loot, 1, 1) .. string.sub(found, 3010, 4012)
  local changed = table.concat(merged.bundles, ",") ~= table.concat(own.bundles, ",") or
    merged.owned ~= own.owned or merged.packs ~= own.packs or merged.used ~= own.used or
    merged.free ~= own.free or merged.loot ~= own.loot
  if changed and not shop.write(owner, merged) then return false end
  state.seen = { owner = owner, shop = state.shop.record, hints = state.hints.record, owned = merged.owned,
    bundles = state.bundles.record, counts = table.concat(merged.bundles, ","),
    packs = merged.packs, used = merged.used, free = merged.free, loot = merged.loot }
  return changed
end

-- A temporary account is this device's own identity, so the wallet kept on
-- the device moves to it. Only an empty account takes it, and its chest is
-- then handed over to the records like any earlier total.
function records.takeDevice(owner)
  if not coins.recover("") or not coins.recover(owner) then return false end
  if not shop.recoverHints("") or not shop.recoverHints(owner) then return false end
  local marks, plan, own = coins.marks(""), chest.read(""), shop.read("")
  local mine, saved, wallet = coins.marks(owner), chest.read(owner), shop.read(owner)
  if not marks or not plan or not own or not mine or not saved or not wallet then return false end
  local unused = blankShop(wallet)
  -- Record only transfers into empty slots. Matching balances alone do
  -- not prove that a previous attempt wrote the destination. The three
  -- canonical encodings contain no newlines and exclude the profile ID.
  local key = "earned.shovey.wallet-transfer." .. owner .. ".v1"
  local intent, missing = storage.read(key)
  if missing then
    local levels = marks:find("1") and not mine:find("1") and marks or ""
    local days = plan.days > 0 and saved.days == 0 and chest.encode(plan) or ""
    local hints = unused and not blankShop(own) and shop.encode("", own) or ""
    if levels == "" and days == "" and hints == "" then return true end
    intent = levels .. "\n" .. days .. "\n" .. hints
    if not storage.write(key, intent) then return false end
  end
  if not intent then return false end
  local levels, days, hints = intent:match("^([^\n]*)\n([^\n]*)\n([^\n]*)$")
  if not levels then return false end
  -- A failed remove can leave two durable copies. Only finish that remove
  -- if the guest is unchanged and the destination has the exact payload.
  if levels ~= "" and levels == marks and (mine == levels or not mine:find("1")) then
    if mine ~= levels and not coins.write(owner, marks) then return false end
    if not coins.clear("") then return false end
  end
  if days ~= "" and days == chest.encode(plan) and (saved.days == 0 or chest.encode(saved) == days) then
    if saved.days == 0 then
      local marker, fresh = storage.read(imported(owner))
      if not fresh and (not marker or not storage.restore(imported(owner), nil)) then return false end
      if not chest.write(owner, plan) then return false end
    end
    if not chest.clear("") then return false end
  end
  if hints ~= "" and hints == shop.encode("", own) and (unused or shop.encode("", wallet) == hints) then
    if unused and not shop.write(owner, own) then return false end
    if not shop.clear("") then return false end
  end
  return storage.restore(key, nil)
end

local function note(state, now, owner, cause)
  local seen = state.noted
  if not seen or seen.owner ~= owner or seen.version ~= storage.version or not storage.settled() then
    local version = storage.version
    local plan, marks, own = chest.read(owner), coins.marks(owner), shop.read(owner)
    if not plan or not marks or not own then return end
    seen = { owner = owner, version = version, chest = plan.coins, levels = ones(marks) * coins.AMOUNT, spent = own.spent }
    state.noted = seen
  end
  history.note(state, now, owner, cause, seen.chest, seen.levels, seen.spent, shop.purchasedCoins(owner))
end

-- The wallet files and the records agreed on the last pass, and neither has
-- changed since.
local function settled(state, owner, list)
  local seen = state.settled
  if not seen or seen.owner ~= owner or seen.version ~= storage.version or #seen ~= #list or not storage.settled() then return false end
  for index, session in ipairs(list) do if seen[index] ~= session.record then return false end end
  return true
end

local function settle(state, owner, list)
  local seen = { owner = owner, version = storage.version }
  state.settled = nil
  for index, session in ipairs(list) do
    if not session.durable then return end
    seen[index] = session.record
  end
  state.settled = seen
end

-- Reserve the guest before moving any part of it. The final marker remains
-- the original plain owner ID after all records have been adopted.
function records.reserveGuest(owner)
  local taken, missing = storage.read(records.guestMarker)
  if missing then return storage.write(records.guestMarker, "pending." .. owner) end
  return taken == "pending." .. owner
end

-- Returns true when the wallet files of the current owner changed.
function records.pump(state, now, playing, localOnly, outOfTime)
  local owner = account.owner()
  if playing then return false end
  if state.scan and (state.scan.owner ~= owner or localOnly) then
    state.scan, state.at = nil, 0
  end
  if state.transferOwner and (state.transferOwner ~= owner or not account.temporary() or account.replaced()) then
    state.transferOwner, state.transferDelay, state.transferAt = nil, nil, nil
  end
  if owner == nil then return false end
  -- A chest can be opened before the next periodic wallet poll.
  local adopted = false
  if state.recovered ~= owner and (state.recoverOwner ~= owner or now >= state.recoverAt) then
    local done, changed = coins.recover(owner)
    local hintsDone, hintsChanged = shop.recoverHints(owner)
    if done and hintsDone then state.recovered = owner end
    state.recoverOwner, state.recoverAt = owner, now + 1
    adopted = changed or hintsChanged or false
  end
  if account.temporary() and state.taken ~= owner and not account.replaced() then
    -- Retry a brief refusal promptly, then leave slow storage alone between
    -- attempts. A different profile never inherits this deadline.
    if state.transferAt and now < state.transferAt then return false end
    state.transferDelay = math.min(1, (state.transferDelay or 0.02) * 2)
    state.transferOwner, state.transferAt = owner, now + state.transferDelay
    local taken, missing = storage.read(records.guestMarker)
    if not taken and not missing then return false end
    if missing or taken == "pending." .. owner then
      if missing and not records.reserveGuest(owner) then return false end
      if not records.takeDevice(owner) then return false end
      adopted = true
    end
    state.taken = owner
    state.transferOwner, state.transferDelay, state.transferAt = nil, nil, nil
  end
  local scan = state.scan
  if not scan then
    if now < state.at then return adopted end
    if not localOnly then state.at = now + 1 end
    if owner == "" then
      note(state, now, owner, "play")
      return adopted
    end
    for window = FIRST_WINDOW, math.floor(chest.today() / DAYS) do
      state.chest[window] = state.chest[window] or shared.new(CHEST .. window, state.host)
      state.logins[window] = state.logins[window] or shared.new(LOGINS .. window, state.host)
    end
    scan = { owner = owner, list = sessions(state), index = 1 }
  end
  -- Keep the local handoff above atomic. Only the record polls may span
  -- frames, and a status response must never cross a frame boundary.
  local batch = { host = state.host, sparse = true }
  for i = scan.index, #scan.list do
    local session = scan.list[i]
    if session.owner_known and session.owner ~= owner then session.poll_at = 0 end
    if localOnly then shared.openLocal(session, owner, true)
    else shared.pump(session, now, false, false, batch) end
    if outOfTime and outOfTime() then
      scan.index, state.scan = i + 1, scan
      return adopted
    end
  end
  state.scan = nil
  if localOnly then return adopted end
  local ready = true
  for _, session in ipairs(scan.list) do
    if not session.bound or not session.durable or session.owner ~= owner then ready = false end
  end
  local pulled = false
  if ready and not settled(state, owner, scan.list) then
    local version = storage.version
    if mergeLevels(state, owner) then pulled = true end
    local chests = mergeChest(state, owner)
    if chests then pulled = true end
    if mergeShop(state, owner) then pulled = true end
    if not pulled and chests ~= nil and version == storage.version then settle(state, owner, scan.list)
    else state.settled = nil end
  end
  note(state, now, owner, pulled and "sync" or "play")
  return pulled or adopted
end

return records
