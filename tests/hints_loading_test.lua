local fixture = require("./test_support")
local player = require("../game/player")

local mini = os.getenv("SHOVEY_TEST_MINI") == "1"
local clock, titleImages = 0, 0
love.timer = { getTime = function() clock = clock + 0.01; return clock end }
local ready, images, drawings, reads, flushes = false, 0, 0, 0, 0
local stored = {
  ["legacy-import.v1"] = "1", ["legacy-wallet-import.v1"] = "1", ["legacy-progress-import.v1"] = "1",
  language = "en", controls = "on", sound = mini and "on" or "muted",
  ["level-updates"] = "off",
}
love.filesystem = {
  isReady = function() return ready end,
  flush = function() flushes = flushes + 1; return ready end,
  remove = function(path) assert(ready and stored[path]); stored[path] = nil; return true end,
  isMissing = function(path) return ready and not stored[path] end,
  getInfo = function(path) return stored[path] and { type = "file" } end,
  read = function(path)
    assert(ready, "the player cannot read records while browser storage is mounting")
    reads = reads + 1
    if path == "levels/approved.boards" or path == "assets/shovey/sprites/atlas.frames" then return fixture.read(path) end
    return stored[path]
  end,
  write = function(path, value) assert(ready); stored[path] = value; return true end,
}
love.graphics = {
  getDimensions = function() return 390, 844 end,
  newImage = function(path)
    if path:match("^assets/player/") then titleImages = titleImages + 1 end
    if path == "assets/shovey/shop/profile-96.png" or path == "assets/player/shovey-logo.png" or path == "assets/player/shovey-portrait.jpg" then
      return { setFilter = function() end, getWidth = function() return 1200 end, getHeight = function() return 410 end }
    end
    assert(ready and path:match("^assets/shovey/sprites/"))
    images = images + 1
    return { setFilter = function() end }
  end,
  newFont = function() return { getHeight = function() return 26 end } end,
  setFont = function() end, printf = function(value) assert(value == "Shovey") end,
  setColor = function() end, rectangle = function() end, circle = function() end,
  draw = function() drawings = drawings + 1 end,
  setBackgroundColor = function() assert(ready) end,
}
local sources, plays, stops = 0, 0, 0
love.audio = {
  newSource = function(path, mode)
    assert(ready and mode == "static" and path:match("^assets/shovey/sounds/"))
    assert(fixture.read(path):sub(1, 4) == "RIFF")
    sources = sources + 1
    return { path = path, play = function() plays = plays + 1 end, stop = function() stops = stops + 1 end }
  end,
}
love.mouse = { isCursorSupported = function() return false end }
local android = os.getenv("SHOVEY_TEST_ANDROID_GUEST") == "1"
love.keyboard = { setTextInput = function(enabled) assert(not enabled) end }
love.system = { getOS = function() return mini and "Web" or android and "Android" or "Linux" end,
  getURLParameter = function(name) if mini and name == "mini" then return "" end end }
local owner, requests, polls = string.rep("a", 64), 0, 0
if android then
  stored["earned.shovey.rewards.guest.v1"] = '{"pending":true,"earned":{"game":"shovey.rewards","unlocked":1,"completed":"1"}}'
  stored["earned.shovey.classic.guest.v1"] = '{"pending":true,"earned":{"game":"shovey.classic","unlocked":2,"completed":"1"}}'
end

local profileReady = false
player:installEntity({ records = function(request)
    if request ~= '{"operation":"status"}' then
      requests = requests + 1
      return '{"status":"pending"}'
    end
    polls = polls + 1
    if android then return '{"status":"done","game_progress":"account-v1","temporary":true,"account":"' .. owner .. '"}' end
    if not profileReady then return '{"status":"unavailable"}' end
    return '{"status":"done","game_progress":"account-v1","account":"local"}'
  end, temporaryAccounts = function(enabled) assert(enabled and player.loaded) end,
  completions = function(request)
    assert(require("../game/puzzle/json").decode(request).expected_owner == "")
    return '{"status":"done"}'
  end,
  leaderboard = function() assert(player.loaded); return '{"status":"saved"}' end,
  gameShop = function() assert(player.loaded); return '{"status":"unavailable"}' end }, {}, { alarms = function() error("unexpected alarm during startup") end })

ready = true
player.load()
love.update(0)
assert(not player.loaded and not player.campaign and reads == 0)
ready = false
for _ = 1, 30 do
  love.update(1)
  love.draw()
  love.keypressed("return")
  assert(not player.loaded and player.page == "title" and not player.game and images == 0 and reads == 0)
end
-- The embedded game draws one small portrait. Elsewhere it is the title's picture and logo.
local each = mini and 1 or 2
assert(drawings == 30 * each)

ready = true
love.update(0)
assert(player.campaign and not player.loaded)
local frames = 0
while not player.loaded and frames < 12 do
  love.draw()
  love.update(0)
  frames = frames + 1
end
assert(frames >= 4 and drawings == (30 + frames) * each, "slow startup steps must yield for drawing")
assert(player.loaded and player.campaign.count == 175 and player.game.level == 1)
print("Startup sound sources", sources)
if mini then
  assert(not player.muted and sources == 9 and #player.sounds == 9)
else
  local play = require("../game/play/shovey_view")
  local settings = require("../game/ui/settings")
  assert(player.muted)
  play.sound(player, 1)
  assert(sources == 0 and plays == 0)
  assert(settings.setMuted(player, false))
  play.sound(player, 1)
  play.sound(player, 1)
  assert(sources == 1 and plays == 2 and stops == 1)
  assert(settings.setMuted(player, true))
  play.sound(player, 2)
  assert(sources == 1 and plays == 2 and stops == 2)
end
print("Startup atlas pages and title images", images, titleImages)
assert(player.sheet and images == 1 and not player.saveFailed)
if mini then
  assert(player.mini and player.page == "play" and not player.pad and titleImages == 1)
  os.exit(0)
end
assert(player.pad and titleImages == 2)
local account = require("../game/profile/account")
if android then
  print("Android startup status and document requests", polls, requests)
  assert(player.allowTemporary and account.temporary() and player.completionPath.owner == owner)
  assert(player.continued == owner and player:latestLevel() == 2, "first tap missed guest progress")
  assert(stored["earned.shovey.guest-adopted.v1"] == owner)
  assert(player.progressSession.durable and player.progressSession.dirty and player.progress.completed[1])
  assert(player.rewards.owner == owner and player.rewards.chest == 1)
  assert(polls == 2 and requests == 0, "document sync must wait until after local startup")
  love.keypressed("return")
  assert(player.page == "play" and player.game.level == 2)
  -- Win immediately, before the first background read has completed.
  local route = player.campaign.solutions[2]
  local moves = require("./completion_path_fixture")
  for i = 1, #route do
    player.game = moves.act(player.completionPath, player.game, route:sub(i, i))
  end
  assert(player.game.won)
  local before, documents, previousFlushes = polls, requests, flushes
  require("../game/play/shovey_view").save(player)
  print("Winning step status checks and document requests", polls - before, requests - documents)
  print("Winning step storage flushes", flushes - previousFlushes)
  assert(flushes == previousFlushes + 1 and stored["earned.shovey.wins.guest.v1"] == "1 1")
  assert(not player.saveFailed and not player.checkpointPending and player.completionPath.submitted)
  assert(polls == before and requests == documents)
  local shared = require("../game/profile/shared_progress")
  local reopened = shared.new("shovey.classic", player.progressSession.host)
  assert(shared.openLocal(reopened, owner) and reopened.dirty and reopened.record.completed == "11")
  player:back()
  love.window = { hasFocus = function() return false end }
  love.update(0.1)
  assert(not stored["earned.shovey.wins.guest.v1"] and not stored["earned.shovey.wins.guest.v1.1"])
  assert(requests > documents and player.progressSession.dirty and player.progress.completed[1] and player.progress.completed[2])
  assert(not player:earnedWin(string.rep("b", 64)))
  print("First tap played level 2, background sync pending with the local win intact")
  os.exit(0)
end
assert(account.openingGuest() and account.owner() == "", "native launch needs a local guest while profile storage opens")
assert(not player.allowTemporary and player.completionPath.owner == "")
assert(player.progressSession.bound and player.progressSession.durable and player.progressSession.owner == "")
profileReady = true
for _ = 1, 30 do love.update(0.1) end
assert(not account.openingGuest() and account.owner() == "")
assert(images == 1, "ready frames do not reopen the atlas")

local engine = require("../game/puzzle/engine")
local wallet = require("../game/shop/shop_state")
local replay = require("../game/puzzle/level_replay")
for _, page in ipairs({ "editor", "editor_edit", "editor_levels", "editor_test", "editor_export", "editor_import", "editor_hints", "editor_collections", "editor_explore" }) do
  player:open(page)
  assert(player.page == "title" and not player.editor and #player.history == 0)
end
love.keypressed("e")
assert(player.page == "title")
love.keypressed("return")
assert(player.page == "play" and not player.editor)
for level = 1, player.campaign.count do
  assert(engine.ShoveyLoad(player.campaign, player.game, level))
  love.keypressed("h")
  assert(player.page == "hints" and not player.hintEmpty)
  for _ = 1, 8 do
    love.update(1 / 60)
    if player.hint.accepted then break end
  end
  local hint = player.hint
  assert(hint.accepted and hint.preview and #hint.preview > 0 and not hint.restart, "player hint for level " .. level)
  assert(wallet.hintFree(level) == 2 and player.game.moves == 0)
  love.keypressed("escape")
  love.keypressed("h")
  love.update(1 / 60)
  assert(player.hint == hint and wallet.hintFree(level) == 2, "reopening never pays twice")
  love.keypressed("escape")
  local result = hint.target
  for at = hint.match, #hint.route do replay.action(result, string.sub(hint.route, at, at)) end
  assert(result.won and not result.lost, "in-game hint wins level " .. level)
end
print("Hints: all 175 levels return winning directions through player input and update in at most eight frames")
print("Loading: pending storage blocks reads and input, then the shipped campaign and atlas open exactly once")
os.exit(0)
