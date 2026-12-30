-- The voyage home is prepared ahead in small parts, moves with few draws, and
-- the credits lead back to the title. SHOVEY_FINALE_OUTPUT=DIR saves pictures.
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local board = require("../game/play/shovey_board")
local finale = require("../game/play/finale")
local play = require("../game/play/shovey_view")
local orientation = require("../game/ui/orientation")

function love.conf(settings)
  settings.identity = "shovey-finale-test"
end

local campaign = require("./test_support").campaign()
local atlas = require("../game/ui/sprite_atlas")
local sheet
local directory = os.getenv("SHOVEY_FINALE_OUTPUT")

local function voyage(width, height)
  local view = { game = {}, mini = true, offerControls = true, campaign = campaign, sheet = sheet,
    width = width, height = height, now = 0, tickAt = 1, rewards = { chest = 0 }, targets = {} }
  function view:score() return 1000, 3 end
  function view:leaveFinale() self.left = true end
  local game = view.game
  assert(engine.ShoveyLoad(campaign, game, campaign.count))
  local canvas = love.graphics.newCanvas(width, height)
  local function picture(name)
    view.targets = {}
    canvas:renderTo(function() love.graphics.clear(0, 0, 0, 1); play.draw(view) end)
    if directory and name then
      local out = assert(io.open(string.format("%s/%dx%d-%s.png", directory, width, height, name), "wb"))
      out:write(canvas:newImageData():encode("png"):getString())
      out:close()
    end
  end
  picture("board")
  local boat
  for at = 0, rules.SHOVEY_CELLS - 1 do if game.ground[at] == rules.SHOVEY_BOAT then boat = at end end
  game.player, game.won, game.direction, view.finaleDismissed = assert(boat), true, 2, true
  view.wonAt, view.layers = 0, nil
  local parts = 1
  while not finale.prepare(view, 0) do parts = parts + 1 end
  assert(parts > 100, "the voyage is prepared in " .. parts .. " parts")
  while not (view.finale and view.finale.wonAt) do play.update(view); picture() end
  local start = view.now
  for _, at in ipairs({ 0.2, 0.6, 1.1, 1.7, 2.5, 4, 6, 8, 10, 12, 14 }) do
    view.now = start + at
    play.update(view)
    picture(string.format("%04d", at * 100))
  end
  -- Everything around the boat is painted already.
  local draw, draws = love.graphics.draw, 0
  love.graphics.draw = function(...) draws = draws + 1; draw(...) end
  picture()
  love.graphics.draw = draw
  assert(draws <= 20, "the voyage takes " .. draws .. " draws")
  for _, at in ipairs({ 14.6, 14.7, 17, 30 }) do
    view.now = start + at
    play.update(view)
    picture(string.format("%04d", at * 100))
  end
  assert(not view.left)
  while not view.left and view.now < start + 120 do
    view.now = view.now + 0.5
    play.update(view)
    picture()
  end
  assert(view.left, "the credits do not lead back to the title")
  print("Voyage", width, height, "draws", draws, "home after", math.floor(view.now - start))
end

function love.load()
  assert(love.filesystem.setSource("."))
  sheet = atlas.load()
  assert(require("../game/i18n/locales").select("en"))
  voyage(390, 844)
  voyage(820, 480)
  love.event.quit()
end
