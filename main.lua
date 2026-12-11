-- The public production entry. conf.lua sets the window and save identity.
-- Island opens as a separately verified guest when the catalog enables it.
local player = require("./game/player")
player:installEntity(require("waozi/entity/hosted"), require("ziran/love/ui"), {
  alarms = require("ziran/host").service("alarms"),
})
player:installIsland(require("./game/island_guest"))
love.load = player.load
