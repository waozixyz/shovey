local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local progress = require("../game/profile/progress")
local secret = require("../game/play/secret_travel")

local campaign = fixture.campaign()
local board, state = {}, progress.ShoveyProgressNew()
assert(engine.ShoveyLoad(campaign, board, secret.CHEST_PARENT_LEVEL))
board.player, board.moves, board.direction = 9 * rules.SHOVEY_WIDTH, 17, 0
state.unlocked = secret.CHEST_PARENT_LEVEL
assert(secret.edge(campaign, board, nil, 0), "fixture must stand at the real cove entrance")
local path = os.getenv("SHOVEY_CHEST_FIXTURE") or "build/chest-fixture.txt"
local file = assert(io.open(path, "wb"))
assert(file:write(progress.ShoveyCampaignSave(campaign, state, board)))
assert(file:close())
os.exit(0)
