-- Explicit Android distribution identity for Entity funding.
local player = require("./game/player")
player.edition = "fdroid"
require("./main")
-- Ziran starts the game loop only for an entry file that uses love itself.
love.load = player.load
