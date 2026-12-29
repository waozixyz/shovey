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
-- A floor pickup must outlive the step that earned it, even on a failed write.
local shop = require("../game/shop/shop_state")
local view = { campaign = campaign, page = "play", mini = true, muted = true, rewards = {}, tickAt = 50, now = 0 }
local function pickup(level)
  view.game = {}
  assert(engine.ShoveyLoad(campaign, view.game, level))
  view.hintFloorLevel, view.hintFloor = level, view.game.player
  play.update(view)
end
store.owner = ""
local attempts = 0
love.filesystem.write = function(name, text)
  if name == "shop.v1.guest" then attempts = attempts + 1; return false end
  return write(name, text)
end
pickup(1)
for i = 1, 119 do
  view.now = i / 60
  play.retryRewards(view, view.now)
  play.update(view)
end
print("Guest hint writes in two seconds of refusal", attempts)
assert(attempts > 0 and attempts <= 8)
pickup(2)
assert(store.durable["shop.v1.guest.pending"] and not records.takeDevice(store.b))
store:reload()
store.owner, love.filesystem.write = store.b, write
assert(records.takeDevice(store.b))
play.retryRewards(view)
assert(shop.read(store.b).grants == 2 and shop.read("").grants == 0 and not store.durable["shop.v1.guest.pending"])
assert(shop.hintFound(1) and shop.hintFound(2) and not shop.hintReward(1))
store.owner, store.writable = store.a, false
pickup(3)
view.game.player = view.game.player + 1
store.owner, store.writable = store.b, true
play.retryRewards(view)
assert(shop.read(store.a).grants == 1 and shop.read(store.b).grants == 2)
print("Deferred hints survived leaving the tile, wallet adoption and a profile switch")
-- Drop the view and recover through a new profile pump, including a refused cleanup.
local name = "shop.v1." .. store.b
love.filesystem.read = function(path)
  if path ~= name then return read(path) end
end
pickup(4)
assert(store.durable[name .. ".pending"])
view = nil
store:reload()
love.filesystem.read, love.filesystem.remove = read, function() return false end
state = records.new({})
state.at = 100
records.pump(state, 10, false)
assert(shop.read(store.b).grants == 3 and store.durable[name .. ".pending"])
store:reload()
love.filesystem.remove = remove
local writes = store.writes
records.pump(state, 11, false)
assert(not store.durable[name .. ".pending"] and store.writes == writes and shop.read(store.b).grants == 3)
polls = 0
love.filesystem.read = function(path)
  if path == name .. ".pending" then polls = polls + 1 end
  return read(path)
end
for frame = 1, 120 do records.pump(state, 11 + frame / 60, false) end
assert(polls == 0)
store.staged[name .. ".pending"] = "invalid"
assert(not shop.recoverHints(store.b) and store.staged[name .. ".pending"] == "invalid")
print("Hint retry survived a refused read, reload and interrupted cleanup with zero subsequent idle reads")
-- A newer profile with unavailable storage must not block a different
-- profile whose coin and retry files were both refused before switching.
love.filesystem.read = read
local first, second = string.rep("c", 64), string.rep("d", 64)
local refusing, attemptsByOwner = { [first] = true, [second] = true }, {}
love.filesystem.write = function(path, value)
  local id = path:match("^completion%.coins%.v1%.([a-f]+)")
  if id and refusing[id] then
    if not path:find("pending", 1, true) then attemptsByOwner[id] = (attemptsByOwner[id] or 0) + 1 end
    return false
  end
  return write(path, value)
end
local retry = { campaign = campaign, rewards = { campaign = 1 }, muted = true, now = 0 }
local function refusedWin(owner, level)
  store.owner = owner
  retry.progress, retry.game = { unlocked = level, completed = {} }, {}
  assert(engine.ShoveyLoad(campaign, retry.game, level))
  retry.game.won = true
  play.save(retry)
  assert(retry.saveFailed and retry.pendingCompletionCoin)
end
refusedWin(first, 3)
refusedWin(second, 6)
refusedWin(first, 9)
refusedWin(second, 12)
retry.now = 0.25
play.retryRewards(retry, retry.now)
print("Two wins per profile, main writes including first retry", attemptsByOwner[first], attemptsByOwner[second])
assert(attemptsByOwner[first] == 3 and attemptsByOwner[second] == 3)
refusing[first] = nil
retry.now = 0.5
play.retryRewards(retry, retry.now)
assert(coins.total(first) == 30 and coins.total(second) == 0 and not retry.reward)
assert(retry.pendingCompletionCoin.owner == second and not retry.pendingCompletionCoin.next)
store:reload()
assert(coins.total(first) == 30)
refusing[second] = nil
play.retryRewards(retry)
assert(not retry.pendingCompletionCoin and retry.reward == 15 and coins.total(second) == 30)
assert(coins.total(first) == 30)
print("One blocked wallet did not delay another profile's memory-only coins")
os.exit(0)
