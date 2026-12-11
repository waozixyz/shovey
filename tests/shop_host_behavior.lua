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

print("Shop host: invalid routes, one history entry, scoped Back, UTC midnight and purchase service boundaries passed")
os.exit(0)
