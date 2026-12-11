local fixture = require("./test_support")
local player = require("../game/player")

local ready, images, drawings, reads = false, 0, 0, 0
local stored = {
  ["legacy-import.v1"] = "1", ["legacy-wallet-import.v1"] = "1",
  language = "en", controls = "on", sound = "muted",
}
love.filesystem = {
  isReady = function() return ready end,
  flush = function() return ready end,
  isMissing = function(path) return ready and not stored[path] end,
  getInfo = function(path) return stored[path] and { type = "file" } end,
  read = function(path)
    assert(ready, "the player cannot read records while browser storage is mounting")
    reads = reads + 1
    if path == "levels/approved.json" or path == "assets/shovey/sprites/atlas.json" then return fixture.read(path) end
    return stored[path]
  end,
  write = function(path, value) assert(ready); stored[path] = value; return true end,
}
love.graphics = {
  getDimensions = function() return 390, 844 end,
  newImage = function(path)
    assert(ready and path:match("^assets/shovey/sprites/"))
    images = images + 1
    return { setFilter = function() end }
  end,
  printf = function(text) assert(text == "…"); drawings = drawings + 1 end,
  setBackgroundColor = function() assert(ready) end,
}
love.mouse = { isCursorSupported = function() return false end }
love.system = { getOS = function() return "Linux" end }

player:installEntity({ records = function()
    return '{"status":"done","game_progress":"account-v1","account":"local"}'
  end }, {})

player.load()
assert(not player.loaded)
for _ = 1, 30 do
  love.update(1)
  love.draw()
  love.keypressed("return")
  assert(not player.loaded and player.page == "title" and not player.game and images == 0 and reads == 0)
end
assert(drawings == 30)

ready = true
love.update(0)
assert(player.loaded and player.campaign.count == 175 and player.game.level == 1)
assert(player.sheet and images == 1 and player.pad and player.muted and not player.saveFailed)
for _ = 1, 30 do love.update(0.1) end
assert(images == 1, "ready frames do not reopen the atlas")

print("Loading: pending storage blocks reads and input, then the shipped campaign and atlas open exactly once")
os.exit(0)
