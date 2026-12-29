local store = require("./shop_storage_fixture").new()
local player = require("../game/player")
local play = require("../game/play/shovey_view")
local engine = require("../game/puzzle/engine")
local coins = require("../game/shop/completion_coins")
local records = require("../game/shop/coin_records")
local progress = require("../game/profile/progress")
local campaign = require("./test_support").campaign()
local write, remove = love.filesystem.write, love.filesystem.remove
local blocked = "completion.coins.v1.guest"
love.filesystem.write = function(name, text) return name ~= blocked and write(name, text) end
player.campaign, player.page, player.mini, player.muted = campaign, "play", true, true
player.rewards = { campaign = 1 }
player.progress = { unlocked = 6, completed = {} }
local function win(level)
  player.game = {}
  assert(engine.ShoveyLoad(campaign, player.game, level))
  player.game.won, player.now, player.wonAt = true, level, level - 1
  play.save(player)
  player:resume()
  assert(player.game.level == level + 1 and player.progress.completed[level], "coin failure blocked Next")
  assert(not player.reward and not player.game.won)
end
win(3)
win(6)
assert(coins.total("") == 0 and store.durable["local.campaign"])
assert(love.filesystem.flush())
store:reload()
local saved, board = progress.load(campaign, love.filesystem.read)
assert(saved.completed[3] and saved.completed[6] and progress.ShoveyHighestUnlocked(campaign, saved) == 7 and board.level == 7)
player.pendingCompletionCoin = nil
local state = records.new({})
state.at = 100
store.owner = store.b
records.pump(state, 1, false)
assert(coins.total(store.b) == 0 and coins.total("") == 0)
store.owner = ""
love.filesystem.write = write
love.filesystem.remove = function() return false end
records.pump(state, 2, false)
assert(coins.total("") == 30, "both offline rewards must survive Next and restart")
store:reload()
love.filesystem.remove = remove
state = records.new({})
state.at = 100
records.pump(state, 3, false)
assert(coins.total("") == 30 and coins.award(3, "") == 0 and coins.award(6, "") == 0)
assert(coins.total(store.b) == 0)
print("Two wins advanced during wallet refusal and recovered once despite interrupted cleanup")
local read, polls = love.filesystem.read, 0
love.filesystem.read = function(name)
  if name == blocked .. ".pending" then polls = polls + 1 end
  return read(name)
end
for frame = 1, 120 do records.pump(state, 3 + frame / 60, false) end
assert(polls == 0)
love.filesystem.read = read
love.filesystem.write = function(name, text) return name ~= blocked and write(name, text) end
player.progress.unlocked = 9
win(9)
assert(coins.total("") == 30 and not records.takeDevice(store.a))
love.filesystem.write = write
store:reload()
assert(records.takeDevice(store.a) and coins.total(store.a) == 45 and coins.total("") == 0)
play.retryRewards(player)
assert(records.takeDevice(store.a) and coins.total(store.a) == 45 and coins.total("") == 0)
store.owner, store.writable = store.b, false
player.progress.unlocked = 12
win(12)
store.writable = true
play.retryRewards(player)
assert(not player.pendingCompletionCoin and not player.reward)
assert(coins.total(store.b) == 15 and coins.total(store.a) == 45 and coins.total("") == 0)
print("No idle journal reads, guest adoption credited once, memory retry isolated by profile")
os.exit(0)
