local account = require("../game/profile/account")
local chest = require("../game/shop/daily_chest")
local locales = require("../game/i18n/locales")
local shop = require("../game/shop/shop_view")
local theme = require("../game/ui/shovey_theme")

local atlas = require("../game/ui/sprite_atlas")
local board = require("../game/play/shovey_board")
local engine = require("../game/puzzle/engine")
local fixture = require("./test_support")
local wallet = require("../game/shop/shop_state")
local page = assert(os.getenv("SHOVEY_SHOP_FIXTURE"))
local marker = assert(os.getenv("SHOVEY_SHOP_READY"))
local owner = string.rep("a", 64)
local view = { page = (page == "shop" or page == "hints") and "shop" or "rewards",
  width = 320, height = 568, now = 1, scroll = 0 }
if page == "wide" then view.width, view.height = 900, 500 end
if page == "hints" then view.shopTab = "hints" end
local playing = page == "meadow" or page == "meadow-wide"
if page == "meadow-wide" then view.width, view.height = 900, 500 end
local frames = 0

function love.conf(settings)
  settings.identity = "shovey-shop-raster"
  settings.window.width, settings.window.height = view.width, view.height
  settings.window.title = "Shovey shop fixture"
end

function love.load()
  assert(love.filesystem.isReady() and love.filesystem.write("language", "en"))
  locales.load()
  account.install({
    records = function()
      return '{"status":"done","game_progress":"account-v1","account":"' .. owner .. '"}'
    end,
    gameShop = function(request)
      assert(request == "status")
      return '{"status":"done","owner":"' .. owner .. '","connected":true,"shovey_owned":0,"shovey_coins":400}'
    end,
    dew = function() return '{"units":12000000}' end,
  })
  assert(account.pump())
  assert(chest.ready(chest.load(), chest.today()))
  if playing or page == "wide" or page == "claimed" then
    local today = chest.today()
    for day = today - 6, today - 1 do assert(chest.claim(day)) end
    if playing or page == "claimed" then assert(chest.claim(today)) end
  end
  shop.open(view)
  if playing then
    assert(wallet.select(8) and wallet.skin() == 8 and not wallet.owned(9))
    view.sheet, view.game = atlas.load(), {}
    assert(engine.ShoveyLoad(fixture.campaign(), view.game, 1))
    view.grid = board.layout(0, 0, view.width, view.height, page == "meadow-wide", true)
  end
end

function love.draw()
  view.targets = {}
  theme.box(0, 0, view.width, view.height, theme.background)
  if playing then
    board.draw(view.sheet, view.game, view.grid, board.layers(view.game, 0, view.grid.landscape), wallet.skin(), true)
  else
    shop.draw(view)
  end
  frames = frames + 1
  if frames == 3 then assert(io.open(marker, "w")):close() end
end
