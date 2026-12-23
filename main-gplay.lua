-- Explicit Android distribution identity for Entity funding.
local player = require("./game/player")
player.edition = "gplay"
require("./main")
-- Ziran starts the game loop only for an entry file that uses love itself.
love.load = player.load
