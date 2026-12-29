-- Compare the previous snapshot check and tracked checkpoints on the same
-- real walk. Include the initial save and route writes to synthetic storage.
local play = require("../../game/play/shovey_view")
local engine = require("../../game/puzzle/engine")
local progress = require("../../game/profile/progress")
local fixture = require("../../tests/completion_path_fixture")
local campaign = require("../../tests/test_support").campaign()
local solution = campaign.solutions[1]
local function run(tracked, verify)
  local disk = fixture.new()
  love = { filesystem = { write = disk.write } }
  local path, game = fixture.start(disk, 1, campaign.boards[1], "")
  local view = { game = game, campaign = campaign, page = "play", completionPath = path,
    progress = progress.ShoveyProgressNew(), muted = true, mini = true, now = 0,
    checkpointCache = { tracked = tracked } }
  local start = os.clock()
  for i = 0, 50 do
    view.now = i / 10
    if i == 0 then play.save(view) else
      play.act(view, tonumber(solution:sub(i, i)))
      play.saveStep(view)
    end
    if verify then
      assert(view.game.moves == i and not view.saveFailed and view.checkpointCache.tracked == tracked)
      local checkpoint = engine.ShoveySave(campaign, view.game)
      assert(disk.records["local.campaign"] == progress.ShoveyCampaignSave(campaign, view.progress, view.game, checkpoint))
      assert(path.decode(disk.records["local.path.meta"]).checkpoint == checkpoint)
      assert(path.actions == solution:sub(1, i))
    end
  end
  return (os.clock() - start) * 1000, disk.writes
end
local _, reference = run(false, true)
local _, actual = run(true, true)
assert(reference == actual)
print("51 exact campaign and route checkpoints, writes per run", actual)
for pair = 1, 5 do
  local full, kept
  if pair % 2 == 1 then full = run(false); kept = run(true)
  else kept = run(true); full = run(false) end
  print("Level 1 CPU ms snapshot / tracked", full, kept)
end
os.exit(0)
