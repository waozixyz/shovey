local store = require("./shop_storage_fixture").new()
local account = require("../game/profile/account")
local shop = require("../game/shop/shop_state")
local chest = require("../game/shop/daily_chest")
local coins = require("../game/shop/completion_coins")
local play = require("../game/play/shovey_view")
local fixture = require("./test_support")
local a, b = store.a, store.b
local status, ledgerOwner, owned, total, connected = "done", a, "0", "0", true
local purchaseStatus, purchases, reports = "pending", {}, {}
local switchOnStatus, switchOnPurchase, switchOnSkin
account.pump = function() end
account.shop = function(request)
  local state = status
  if request ~= "status" then
    purchases[#purchases + 1] = request
    state = purchaseStatus
    if switchOnPurchase then store.owner, switchOnPurchase = b, false end
  elseif switchOnStatus then
    store.owner, switchOnStatus = b, false
  end
  return string.format('{"owner":"%s","status":"%s","connected":%s,"shovey_owned":%s,"shovey_coins":%s,' ..
    '"owned":1023,"coins":999999}', ledgerOwner, state, tostring(connected), owned, total)
end
account.leaderboard = function(request)
  reports[#reports + 1] = { store.owner, request }
  if switchOnSkin then store.owner, switchOnSkin = a, false end
  return '{"status":"saved"}'
end
local clock = 0
local function poll()
  clock = clock + 6
  shop.pump(clock)
end
local function restart(owner)
  store:reload()
  store.owner = nil
  assert(not shop.load())
  store.owner = owner
  shop.load()
end
local function earn(first, days)
  for day = first, first + days - 1 do assert(chest.claim(day)) end
  return assert(chest.load()).coins
end

store.owner = a
poll()
assert(shop.names[4] == "night" and shop.names[5] == "crystal")
assert(shop.paid[4].units == 10000000 and shop.paid[5].units == 30000000)
assert(#fixture.read("assets/shovey/sprites/skin-7-player-down.png") > 0 and shop.names[8] == "meadow" and shop.names[9] == "starlight" and not shop.names[10])
assert(shop.owned(0) and shop.skin() == 0 and shop.balance() == 0 and #purchases == 0)
assert(not shop.owned(-1) and not shop.owned(8) and not shop.select(1) and not shop.buy(0) and not shop.buy(8))
assert(earn(100, 7) == 300 and shop.buy(1) and shop.balance() == 200 and shop.owned(1))
local writes = store.writes
assert(not shop.buy(1) and store.writes == writes and #purchases == 0)
assert(shop.select(1) and shop.skin() == 1 and reports[#reports][1] == a and reports[#reports][2] == "skin 1")
local sent = #reports
assert(shop.skin() == 1 and #reports == sent)
store.writable = false
assert(not shop.buy(2) and not shop.owned(2) and not shop.select(0) and shop.balance() == 200 and shop.skin() == 1)
store.writable, store.flushable = true, false
assert(not shop.buy(2) and not shop.owned(2))
store.flushable = true
assert(shop.load() and shop.balance() == 200)
restart(a)
assert(shop.balance() == 200 and shop.skin() == 1 and shop.owned(1))
total = "400"
poll(); poll()
assert(shop.balance() == 600)
total = "0"
poll()
assert(shop.balance() == 200 and not shop.owned(4) and not shop.owned(5))
assert(shop.buy(4) and purchases[#purchases] == "shovey.night" and not shop.owned(4))
owned, status = "8192", "pending"
poll()
assert(not shop.owned(4) and not shop.select(4))
status = "failed"
poll()
assert(not shop.owned(4))
status, ledgerOwner = "done", b
poll()
assert(not shop.owned(4))
ledgerOwner = a
poll()
assert(shop.owned(4) and shop.select(4) and shop.skin() == 4)
restart(a)
assert(not shop.owned(4) and shop.skin() == 0)
poll()
assert(shop.skin() == 4 and shop.buy(5) and purchases[#purchases] == "shovey.crystal" and not shop.owned(5))
purchaseStatus = "failed"
assert(not shop.buy(5) and not shop.owned(5))
purchaseStatus, owned = "pending", "24576"
poll()
assert(shop.owned(5) and not shop.buyCoins(0) and not shop.buyCoins(4))
assert(shop.buyCoins(2) and purchases[#purchases] == "shovey-coins:2")
status, total = "pending", "400"
poll()
assert(shop.balance() == 200 and not shop.buyCoins(1))
status = "done"
poll(); poll()
assert(shop.balance() == 600)

store.owner = b
assert(shop.skin() == 0 and shop.balance() == 0 and not shop.owned(1) and not shop.owned(4))
assert(earn(100, 7) == 300 and shop.buy(2) and shop.select(2) and shop.balance() == 100)
store.owner = a
assert(shop.owned(1) and not shop.owned(2) and shop.skin() == 0)
poll()
assert(shop.skin() == 4 and shop.balance() == 600)
store.owner = ""
assert(shop.balance() == 0 and not shop.owned(1) and not shop.owned(4) and not shop.buyCoins(1))
assert(earn(100, 4) == 110 and shop.buy(1) and shop.select(1))
store.owner = b
assert(shop.skin() == 2 and not shop.owned(1))
ledgerOwner, owned = b, "8192.5"
poll()
assert(not shop.owned(4) and shop.balance() == 100)
owned, total = "8192", "-1"
poll()
assert(not shop.owned(4))
total, connected = "400", false
poll()
assert(not shop.owned(4) and shop.balance() == 100)
store.owner = nil
assert(shop.skin() == 0 and shop.balance() == 0 and not shop.buy(1))
store.owner, connected, ledgerOwner, switchOnStatus = a, true, a, true
poll()
assert(store.owner == b and not shop.owned(4) and shop.skin() == 2)
store.owner, switchOnPurchase = a, true
assert(not shop.buy(5) and store.owner == b and not shop.owned(4) and shop.skin() == 2)

local key = "shop.v1." .. b
local good = store.staged[key]
store.staged[key] = '{"version":1,"owner":"' .. b .. '","selected":2,"owned":4,"spent":0}'
assert(not shop.load() and not shop.buy(1) and not shop.select(1))
store.staged[key] = '{"version":1,"owner":"' .. b .. '","selected":4,"owned":16,"spent":0}'
assert(not shop.load() and not shop.owned(4) and shop.skin() == 0)
store.staged[key] = good
assert(shop.load())
store.owner = ""
sent = #reports
assert(shop.skin() == 1 and #reports == sent)
store.owner, switchOnSkin = b, true
assert(shop.skin() == 0 and store.owner == a)
local expected, selected, daily = shop.display(true)
store.owner, switchOnSkin = b, true
local visible, skin, plan = shop.display(false)
assert(store.owner == a and visible == expected and skin == selected and plan.coins == daily.coins)

store.staged, store.durable = {}, {}
restart(a)
status, owned, total = "done", "0", "0"
poll()
local campaign = fixture.campaign()
local function save(level, won, unlocked, alreadyWon)
  local game = {}
  assert(require("../game/puzzle/engine").ShoveyLoad(campaign, game, level))
  game.won = won
  local view = { campaign = campaign, game = game, progress = { unlocked = unlocked, completed = {} },
    muted = true, rewards = { campaign = 0 }, now = 10 }
  if alreadyWon then view.progress.completed[level] = true end
  play.save(view)
  return view
end
assert(not save(3, false, 3).pendingCompletionCoin and coins.total(a) == 0)
assert(not save(3, true, 3, true).pendingCompletionCoin and coins.total(a) == 0)
assert(not save(2, true, 3).pendingCompletionCoin and not save(3, true, 2).pendingCompletionCoin and coins.total(a) == 0)
store.writable = false
local pending = save(3, true, 3)
assert(pending.pendingCompletionCoin.owner == a and pending.saveFailed and shop.balance() == 0)
store.owner, store.writable = b, true
play.retryRewards(pending)
assert(not pending.pendingCompletionCoin and not pending.reward and shop.balance() == 0 and coins.total(a) == 15)
restart(a)
assert(shop.balance() == 15 and not save(3, true, 3).reward and coins.total(a) == 15)
local flushes = store.flushes
assert(shop.balance() == 15 and shop.balance() == 15 and store.flushes == flushes)
store.flushable = false
pending = save(6, true, 6)
assert(pending.pendingCompletionCoin and pending.saveFailed and coins.total(a) == 0)
store.flushable = true
play.retryRewards(pending)
assert(not pending.pendingCompletionCoin and shop.balance() == 30)
assert(earn(100, 3) == 75)
total = "200"
poll()
assert(shop.balance() == 305 and shop.buy(1) and shop.balance() == 205)
restart(a); poll()
assert(shop.balance() == 205 and shop.owned(1))
store.owner = ""
assert(shop.balance() == 0 and coins.total() == 0)
store.owner = b
assert(shop.balance() == 0 and coins.total() == 0)

store.owner = ""
assert(earn(100, 7) == 300 and shop.hintFree(1) == 3 and shop.hintBank() == 3)
for _ = 1, 3 do assert(shop.hintUse(1)) end
assert(shop.hintFree(1) == 0 and shop.hintUse(1) and shop.hintBank() == 2)
restart("")
assert(shop.hintFree(1) == 0 and shop.hintFree(2) == 3 and shop.hintBank() == 2)
store.writable = false
assert(not shop.hintUse(2) and shop.hintFree(2) == 3)
store.writable, store.flushable = true, false
assert(not shop.hintUse(2))
assert(store.staged["shop.v1.guest"] == store.durable["shop.v1.guest"])
store.flushable = true
restart("")
assert(shop.hintFree(2) == 3 and shop.hintReward(7) and not shop.hintReward(7) and shop.hintBank() == 3)
assert(shop.owned(8) and not shop.owned(9) and not shop.buy(8) and not shop.select(9))
assert(shop.select(8) and shop.skin() == 8)
store.flushable = false
assert(not shop.buyHints(2))
store.flushable = true
restart("")
assert(shop.skin() == 8 and shop.balance() == 300 and shop.hintBank() == 3)
assert(shop.buyHints(1) and shop.hintBank() == 4 and shop.balance() == 288)
assert(shop.buyHints(2) and shop.hintBank() == 9 and shop.balance() == 238)
assert(shop.buyHints(3) and shop.hintBank() == 19 and shop.balance() == 148)
assert(not shop.buyHints(0) and not shop.buyHints(4))
restart("")
assert(shop.hintBank() == 19 and not shop.hintReward(7) and shop.hintFree(1) == 0)
store.owner = b
assert(shop.hintFree(1) == 3 and shop.hintBank() == 0 and shop.hintUse(1) and not shop.owned(8) and not shop.buyHints(1))
store.owner = ""
assert(shop.hintFree(1) == 0 and shop.hintBank() == 19)
assert(shop.buy(1) and shop.select(1) and shop.hintFree(1) == 0 and shop.hintBank() == 19)
assert(not shop.buyHints(2) and shop.balance() == 48)
assert(shop.hintReward(1003) and not shop.hintReward(1003) and shop.hintBank() == 20)
assert(earn(107, 7) == 600 and shop.select(9) and shop.skin() == 9)
restart("")
assert(shop.skin() == 9 and shop.hintBank() == 23 and shop.balance() == 348)

-- An existing three-pack remains three hints for 30, even after buying a new tier.
local zeros = string.rep("0", 1004)
store.staged["shop.v1.guest"] = '{"version":1,"owner":"","selected":0,"owned":0,"spent":30,' ..
  '"hint_packs":1,"hint_used":2,"hint_free":"' .. zeros .. '","hint_loot":"' .. zeros .. '"}'
assert(shop.load() and shop.hintBank() == 7 and shop.balance() == 570)
assert(shop.buyHints(2) and shop.balance() == 520)
restart("")
assert(shop.hintBank() == 12 and shop.balance() == 520)

print("Shop wallet: real wardrobe debits, verified ledger, owner races, completion coins and durable hints passed")
os.exit(0)
