local store = require("./shop_storage_fixture").new()
local account = require("../game/profile/account")
local chest = require("../game/shop/daily_chest")
local player = require("../game/player")
local wallet = require("../game/shop/shop_state")

local calls = {}
local function send(service, request, reply)
  calls[#calls + 1] = service .. ":" .. request
  return reply
end
store.owner = store.a
local ledgerOwner = store.a
account.install({
  gameShop = function(request)
    local status = request == "status" and "done" or "pending"
    return send("shop", request, ('{"status":"%s","owner":"%s","connected":true,"shovey_owned":0,"shovey_coins":400}')
      :format(status, ledgerOwner))
  end,
  dew = function(request) return send("dew", request, '{"units":6000000}') end,
})
account.pump = function() end

player:open("buy")
player:open("shovey.gold")
assert(player.page == "title" and #player.history == 0 and #calls == 0)
player:open("shop")
assert(player.page == "shop" and #player.history == 1 and calls[1] == "shop:status" and #calls == 1)
player:open("shop")
assert(#player.history == 1 and #calls == 1)
assert(wallet.balance() == 400 and wallet.dewBalance() == 6000000 and calls[2] == "dew:balance")
player.shopConfirm = 1
player:back()
assert(player.page == "shop" and not player.shopConfirm and #player.history == 1 and #calls == 2)
player:back()
assert(player.page == "title" and #player.history == 0 and #calls == 2)

player:open("rewards")
assert(player.page == "rewards" and #player.history == 1 and #calls == 2)
local wallClock = os.time
os.time = function() return 1728086399 end
assert(chest.today() == 20000 and chest.claim(chest.today()) and not chest.claim(chest.today()))
os.time = function() return 1728086400 end
assert(chest.today() == 20001 and chest.claim(chest.today()))
os.time = wallClock
assert(player.now == 0 and wallet.balance() == 445)
player:back()
assert(player.page == "title" and #player.history == 0 and #calls == 2)

assert(not wallet.buy(8) and not wallet.buyCoins(0) and not wallet.buyCoins(4) and #calls == 2)
assert(wallet.buyCoins(1) and calls[3] == "shop:status" and calls[4] == "shop:shovey-coins:1" and #calls == 4)
assert(wallet.balance() == 445)
store.owner = store.b
assert(wallet.balance() == 0 and not wallet.buyCoins(1) and calls[5] == "shop:status" and #calls == 5)

-- Simulate a fresh device and a temporary account joining it. Both devices
-- claimed the same week. Neither the hint grants nor the skin may double.
local records = require("../game/shop/coin_records")
local shared = require("../game/profile/shared_progress")
local json = require("../game/puzzle/json")
local remote = {}
local function sync()
  local host = require("../game/profile/local_records").host()
  host.service = function(raw)
    local request = json.decode(raw)
    if request.operation == "status" then
      return '{"status":"done","game_progress":"account-v1","account":"' .. store.owner .. '"}'
    elseif request.operation == "get" then
      local doc = remote[store.owner .. request.game]
      return doc and '{"status":"done","document":' .. shared.text(doc) .. '}' or '{"status":"missing"}'
    end
    assert(request.operation == "put")
    remote[store.owner .. request.document.game] = request.document
    return '{"status":"done"}'
  end
  local state = records.new(host)
  for tick = 1, 3 do records.pump(state, tick, false) end
  return state
end
os.time = function() return 20014 * 86400 end
local key = "earned.shovey.daily-chest.account." .. store.b .. ".v1"
store.staged[key] = "c1:010700204e0000072c010000"
assert(chest.load().coins == 300 and wallet.hintBank() == 3 and not wallet.owned(8))
for day = 20001, 20007 do assert(chest.claim(day)) end
assert(wallet.buyHints(2) and wallet.hintBank() == 11 and wallet.balance() == 550)
sync()
store.staged, store.durable = {}, {}
assert(wallet.load() and wallet.balance() == 0)
local fresh = sync()
assert(wallet.balance() == 550 and wallet.hintBank() == 11 and wallet.owned(8) and not wallet.owned(9))
assert(chest.load().last == 20007 and not chest.claim(20007))
store.owner = store.a
for day = 20001, 20007 do assert(chest.claim(day)) end
assert(wallet.buyHints(1))
store.owner = store.b
assert(records.join(fresh, store.a) and records.join(fresh, store.a))
records.pump(fresh, 4, false)
assert(wallet.balance() == 538 and wallet.hintBank() == 12 and wallet.owned(8) and not wallet.owned(9))
store.owner = store.a
for day = 20008, 20014 do assert(chest.claim(day)) end
store.owner = store.b
assert(records.join(fresh, store.a))
records.pump(fresh, 5, false)
records.pump(fresh, 6, false)
store:reload()
assert(wallet.load() and wallet.balance() == 838 and wallet.hintBank() == 15 and wallet.owned(9))
assert(not chest.claim(20014))
os.time = wallClock

print("Shop host: log-in sync, account joins, hint packs, exclusive skins, invalid routes, one history entry, scoped Back, UTC midnight and purchase service boundaries passed")
os.exit(0)
