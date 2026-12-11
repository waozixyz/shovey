local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local progress = require("../game/profile/progress")

local campaign = fixture.campaign()
local board, state = {}, progress.ShoveyProgressNew()
state.unlocked = 28
assert(engine.ShoveyLoad(campaign, board, state.unlocked))
print(progress.ShoveyCampaignSave(campaign, state, board))
