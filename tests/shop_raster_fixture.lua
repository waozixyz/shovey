local account = require("../game/profile/account")
local chest = require("../game/shop/daily_chest")
local locales = require("../game/i18n/locales")
local shop = require("../game/shop/shop_view")

local page = assert(os.getenv("SHOVEY_SHOP_FIXTURE"))
local marker = assert(os.getenv("SHOVEY_SHOP_READY"))
local owner = string.rep("a", 64)
local view = { page = page == "shop" and "shop" or "rewards", width = 320, height = 568, now = 1, scroll = 0 }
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
  shop.open(view)
end

function love.draw()
  view.targets = {}
  shop.draw(view)
  frames = frames + 1
  if frames == 3 then assert(io.open(marker, "w")):close() end
end
