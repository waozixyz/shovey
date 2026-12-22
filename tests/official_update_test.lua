local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local json = require("../game/puzzle/json")
local live = require("../game/puzzle/live_campaign")
local official = require("../game/puzzle/official_updates")
local progress = require("../game/profile/progress")

local document = fixture.read("levels/approved.json")
local approved = json.decode(document)
local shipped = levels.ReadCampaign(fixture.read("levels/approved.boards"))
local state = live.new(shipped)
local records, boards = {}, {}
for level = 1, shipped.count do boards[level] = shipped.boards[level] end
local function read(key) return records[key] end
local function write(key, text) records[key] = text; return true end

local function loadCache(number, board)
  boards[number] = board
  local compact = "L2" .. string.format("%03x", shipped.count) .. table.concat(boards)
  assert(live.persist(state, compact, "publication", read, write))
  assert(live.restore(state, read))
end

local variants = { [89] = 1, [90] = 1, [91] = 1, [92] = 1, [93] = 2, [97] = 3, [98] = 3, [99] = 1, [125] = 1 }
for number, count in pairs(variants) do
  assert(#official.retired[number] == count)
  local current = levels.LevelData(approved.levels[number])
  assert(current == shipped.boards[number], "shipped board equals the approved redesign")
  for _, retired in ipairs(official.retired[number]) do
    assert(official.isRetired(number, retired) and not official.isRetired(number - 1, retired))
    assert(not official.isRetired(number, string.sub(retired, 1, -3)), "a truncated board does not match")

    local oldCampaign = { count = shipped.count, boards = { [number] = retired } }
    local game = {}
    assert(engine.ShoveyLoad(oldCampaign, game, number), "the old official board was playable")
    game.moves = 4
    local earned = progress.ShoveyProgressNew()
    earned.unlocked, earned.completed[number], earned.completed[13] = number + 1, true, true
    local saved = progress.ShoveyCampaignSave(oldCampaign, earned, game)

    loadCache(number, retired)
    local campaign = state.campaign
    assert(campaign.boards[number] == current and campaign.boards[96] ~= current)
    local restored, position = progress.ShoveyCampaignRestore(campaign, saved)
    assert(restored and restored.unlocked == number + 1 and restored.completed[number] and restored.completed[13])
    local expected = {}
    assert(engine.ShoveyLoad(campaign, expected, number))
    assert(engine.ShoveySave(campaign, position) == engine.ShoveySave(campaign, expected),
      "the old position restarts on the redesign with completion and unlock preserved")

    local last = string.sub(retired, -2) == "3b" and "3a" or "3b"
    local custom = string.sub(retired, 1, -3) .. last
    loadCache(number, custom)
    campaign = state.campaign
    assert(campaign.boards[number] == custom, "one different cell preserves a custom board byte for byte")
    assert(engine.ShoveyLoad(campaign, game, number))
    game.moves = 4
    saved = progress.ShoveyCampaignSave(campaign, earned, game)
    restored, position = progress.ShoveyCampaignRestore(campaign, saved)
    assert(restored and restored.unlocked == number + 1 and restored.completed[number] and restored.completed[13])
    assert(engine.ShoveySave(campaign, position) == engine.ShoveySave(campaign, game))

    loadCache(number, current)
    assert(state.campaign.boards[number] == current and engine.ShoveyLoad(state.campaign, game, number))
  end
end
print("Official updates: all 14 retired boards, exact custom bytes, saved positions, completion and unlocks passed")
