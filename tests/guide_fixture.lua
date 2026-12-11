local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local progress = require("../game/profile/progress")

local level = assert(tonumber(os.getenv("SHOVEY_FIXTURE_LEVEL")))
local campaign = fixture.campaign()
local game = {}
assert(level >= 1 and level <= campaign.count and level == math.floor(level))
assert(engine.ShoveyLoad(campaign, game, level))
local state = progress.ShoveyProgressNew()
state.unlocked = level
for earlier = 1, level - 1 do state.completed[earlier] = true end
print(progress.ShoveyCampaignSave(campaign, state, game))
