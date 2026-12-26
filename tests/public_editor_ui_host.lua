-- The real current player/editor and Entity private-level service. Only the
-- publication boundary answers locally, as in the original offline fixture.
local entity = require("waozi/entity/hosted")
local ui = require("ziran/love/ui")
local codec = require("../game/editor/codec")
local edit = require("../game/editor/edit")
local data = require("../tools/levels/authoring")
local driver = require("../tools/editor/driver")
local player = require("../game/player")
player:installEditor(require("../game/editor/editor_view"))
local root = assert(os.getenv("SHOVEY_PUBLIC_EDITOR_TEST_ROOT"))
local provider = {}
for _, method in ipairs({ "records", "levelRecords", "dew", "gameShop", "leaderboard", "completions", "pumpAccounts", "profileView" }) do
  provider[method] = entity[method]
end
provider.publications = function(request)
  local value = codec.read(request)
  if value and value.operation == "publish" then
    assert(data.write(root .. "/fake-publish.json", request))
    return codec.encode({ status = "done", publication = { id = "local-test-publication", format = "shovey-levels-1",
      title = value.title, visibility = value.visibility, author = { alias = "test-author", public_id = "" } } })
  end
  return '{"status":"unavailable"}'
end
player:installEntity(provider, ui, { migrate = function() return true end })
local draw, update = love.draw, love.update
local opened
function love.conf(settings)
  settings.identity = "shovey-public-editor-test"
  settings.window.width, settings.window.height = 1100, 1000
end
function love.load()
  assert(love.filesystem.mountFullPath(love.filesystem.getWorkingDirectory(), "", "read", true))
  player.load()
end
function love.update(dt)
  update(dt)
  if player.loaded and not opened then player:open("editor"); opened = true end
end
function love.draw()
  driver.begin(player)
  draw()
  local state = player.editor
  if not state then return end
  if state.grid then
    local grid = state.grid
    driver.region(player, "editor-board", grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell)
  end
  assert(data.write(root .. "/state.json", codec.encode({ page = player.page, count = #state.catalog.levels,
    id = state.draft and state.draft.id or 0, proof = state.draft and state.draft.proof or "-" })))
  assert(data.write(root .. "/board.hex", edit.hex(state.board or edit.new())))
  driver.pump(player)
end
