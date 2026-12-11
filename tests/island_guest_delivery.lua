local island = require("../game/island_guest")
local locales = require("../game/i18n/locales")
local campaign = require("../src/island/lua/island_campaign")
local engine = require("../src/island/lua/island_engine")
local progress = require("../src/island/lua/island_progress")

local view = { width = 480, height = 820, now = 0, page = "title" }
local step = 0
local level = 1
local total = os.getenv("SHOVEY_ISLAND_TEST_MODE") == "campaign" and campaign.count or 1
local keys = { [0] = "left", "up", "right", "down", "f", "t" }

function love.conf(settings)
  settings.identity = "shovey-island-delivery-test"
  settings.window.width, settings.window.height = view.width, view.height
end

function view:open(page)
  assert(page == "island")
  assert(island.open(self), "the host cannot open the verified Island guest")
  self.page = page
end

function love.load()
  assert(love.filesystem.isReady())
  local source = assert(os.getenv("SHOVEY_ISLAND_FIXTURE"))
  assert(love.filesystem.mountFullPath(source, "", "read", true))
  locales.load()
  assert(love.filesystem.write("sound", "on"))
  assert(island.available(), "staged Island is unavailable from " .. tostring(love.filesystem.getSource()) ..
    "; cover=" .. tostring(love.filesystem.getInfo("assets/player/shovey-island-logo.png", "file") ~= nil) ..
    "; image=" .. tostring(love.filesystem.getInfo("build/shovey-island.zx", "file") ~= nil))
  island.activate(view)
  assert(view.page == "island")
end

function love.draw()
  view.now = view.now + 1
  island.draw(view)
  local route = assert(campaign.routes[level])
  if step == 0 then
    assert(island.key(view, "return"))
  elseif step <= #route then
    assert(island.key(view, assert(keys[engine.IslandRouteAction(route:sub(step, step))])))
  else
    local saved = assert(love.filesystem.read("island/local.campaign"))
    local restored, game = progress.IslandCampaignRestore(campaign, saved)
    assert(restored and restored.completed[level] and restored.unlocked == math.min(level + 1, campaign.count), level)
    assert(game.level == level and game.won and game.moves == progress.IslandLevelPar(campaign, level), level)
    local result = assert(love.filesystem.read("island/result." .. level))
    local signature, moves = string.match(result, "^(%d+) (%d+)$")
    assert(tonumber(signature) == progress.IslandBoardMark(campaign.boards[level]) and tonumber(moves) == game.moves, result)
    assert(not love.filesystem.read("result." .. level))
    if level == 1 or level % 5 == 0 then print("Embedded Island cleared level " .. level) end
    if level < total then
      level, step = level + 1, 0
      return
    end
    assert(island.back(view) and not island.back(view), "board, map, then back to the host")
    print("Island guest: compiled package opened, drew real frames, cleared " .. level .. " levels and wrote only Island records")
    os.exit(0)
  end
  step = step + 1
end
