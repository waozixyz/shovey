local fixture = require("./test_support")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local live = require("../game/puzzle/live_campaign")
local official = require("../game/puzzle/official_updates")
local progress = require("../game/profile/progress")
local replay = require("../game/puzzle/level_replay")

local document = fixture.read("levels/approved.json")
local shipped = levels.ReadCampaign(document)
local state = live.new(shipped)
local records = {}
local function read(key) return records[key] end
local function write(key, text) records[key] = text; return true end
local count = shipped.count
local boards = {}
for level = 1, count do boards[level] = shipped.boards[level] end

assert(live.ID == "435c51fbedc3c928f54124560b46116a" and live.mark("hello") == "1335831723")
local compact = "L2" .. string.format("%03x", count) .. table.concat(boards)
boards[29] = boards[1]
local l1 = "L1" .. string.format("%02x", count) .. table.concat(boards)
assert(live.persist(state, l1, "publication", read, write))
assert(#records["live-campaign-0"] == 49152 and records["live-campaign-5"])
for _, bad in ipairs({ "previous-campaign", "" }) do
  records["live-campaign-base"] = bad
  assert(not live.restore(state, read) and not live.checked(state, "publication", read))
  assert(state.campaign.boards[29] == shipped.boards[29])
end
records["live-campaign-base"] = state.base
assert(not live.checked(state, "publication", read), "a mark without a restored cache is insufficient")
assert(live.restore(state, read) and state.campaign.boards[29] == boards[1], "L1 caches remain playable offline")
assert(live.checked(state, "publication", read) and not live.checked(state, "new-publication", read))

boards[29] = shipped.boards[29]
boards[97] = official.retired[97][1]
local retired = "L2" .. string.format("%03x", count) .. table.concat(boards)
assert(live.persist(state, retired, "publication", read, write))
assert(live.restore(state, read) and state.campaign.boards[97] == shipped.boards[97], "a current cache mark cannot revive a retired board")
local game = {}
assert(engine.ShoveyLoad(state.campaign, game, 97))
local solution = state.campaign.solutions[97]
for at = 1, #solution do replay.action(game, string.sub(solution, at, at)) end
assert(game.won and not game.lost)

local function runCheck(check, text, moves)
  assert(live.begin(check, text))
  for frame = 1, 100000 do
    local status, output = live.step(check, moves)
    if status ~= -1 then return status, output, frame end
  end
  error("campaign validation did not finish")
end

state = live.new(shipped)
local status, actual, frames = runCheck(state, document, 32)
assert(status == 1 and #actual == #compact and state.campaign.count == count and frames > count)
for level = 1, count do assert(not official.isRetired(level, state.campaign.boards[level])) end

local function entry(number, board, route)
  local fields = { '{"number":' .. number, ',"solution":"' .. route .. '"' }
  for layer, name in ipairs({ "cells", "tiles", "decorations" }) do
    local rows = {}
    for row = 1, 20 do
      local at = (layer - 1) * 480 + (row - 1) * 24 + 1
      rows[row] = '"' .. string.sub(board, at, at + 23) .. '"'
    end
    fields[#fields + 1] = ',"' .. name .. '":[' .. table.concat(rows, ",") .. ']'
  end
  return table.concat(fields) .. "}"
end

local entries = {}
for level = 1, count do entries[level] = entry(level, shipped.boards[level], "") end
local prefix = '{"levels":[' .. table.concat(entries, ",")
local extra = entry(count + 1, shipped.boards[1], shipped.solutions[1])
state = live.new(shipped)
status, actual, frames = runCheck(state, prefix .. "," .. extra .. "]}", 1)
assert(status == 1 and state.campaign.count == count + 1 and state.campaign.solutions[count + 1] == shipped.solutions[1])
assert(frames == count + #shipped.solutions[1] + 1, "unchanged boards use one frame and changed boards respect the action budget")
assert(not live.begin(state, '{"levels":{}}'))
local installed = state.campaign
local broken = entry(count + 1, shipped.boards[2], "0")
status = runCheck(state, prefix .. "," .. broken .. "]}", 40)
assert(status == 0 and installed == state.campaign, "an unplayable prefix cannot shorten a verified campaign")
state = live.new(shipped)
status = runCheck(state, prefix .. "," .. broken .. "]}", 40)
assert(status == 1 and state.campaign.count == count, "a playable prefix survives an incompatible extra level")
status = runCheck(state, '{"levels":[' .. table.concat(entries, ",", 1, count - 1) .. "]}", 40)
assert(status == 0 and state.campaign.count == count, "a shorter publication cannot replace shipped levels")

local wide = {}
for level = 1, 300 do wide[level] = shipped.boards[1 + (level - 1) % count] end
local l2 = "L212c" .. table.concat(wide)
assert(live.persist(state, l2, "wide", read, write) and live.restore(state, read) and state.campaign.count == 300)
assert(state.campaign.boards[levels.CHEST_LEVEL] == shipped.boards[levels.CHEST_LEVEL], "cached extensions keep secret rooms")
local earned = progress.ShoveyProgressNew()
earned.unlocked, earned.completed[23], earned.completed[201] = 250, true, true
assert(engine.ShoveyLoad(state.campaign, game, 240))
local saved = progress.ShoveyCampaignSave(state.campaign, earned, game)
local restored, position = progress.ShoveyCampaignRestore(state.campaign, saved)
assert(string.sub(saved, 1, 2) == "C6" and restored.unlocked == 250 and restored.completed[23] and restored.completed[201])
assert(not restored.completed[202] and position.level == 240)

local function writeBroken(key, text)
  if key == "live-campaign-1" then return false end
  return write(key, text)
end
assert(not live.persist(state, compact, "interrupted", read, writeBroken))
assert(not live.restore(live.new(shipped), read), "a partial cache write is never stamped as usable")
print("Live campaign: publication and cache wire formats, prefix rules, verification budget, retired boards and wide progress passed")
