local play = require("../game/play/shovey_view")
local engine = require("../game/puzzle/engine")
local rules = require("../game/puzzle/rules")
local progress = require("../game/profile/progress")
local fixture = require("./completion_path_fixture")
local disk = fixture.new()
love = { filesystem = { write = disk.write } }
local view = { campaign = disk.campaign, page = "play", mini = true, muted = true,
  progress = progress.ShoveyProgressNew(), rewards = { campaign = 1 }, now = 0, tickAt = 1 }
local function exact()
  local fresh = engine.ShoveySave(view.campaign, view.game)
  assert(not view.saveFailed and disk.records["local.campaign"] ==
    progress.ShoveyCampaignSave(view.campaign, view.progress, view.game, fresh))
  assert(view.completionPath.decode(disk.records["local.path.meta"]).checkpoint == fresh)
end
local function start(edits)
  view.completionPath, view.game = fixture.start(disk, 1, fixture.map(edits), "")
  view.effects, view.now, view.tickAt = nil, 0, 1
  play.save(view)
  exact()
end
start({ { 0, 14, 9 }, { 0, 15, 0 }, { 0, 18, 7 } })
play.act(view, 2)
play.finishStep(view)
assert(view.game.objects[15] == 9 and view.checkpointCache and view.previousBoard)
-- A second input before the deferred write must retain the pushed crate.
play.act(view, 0)
play.saveStep(view)
exact()
start({ { 1, 14, 70 }, { 0, 15, 0 }, { 0, 18, 7 } })
play.act(view, 2)
assert(view.slide)
view.now = 0.1
play.update(view)
assert(not view.slide and view.game.player == 15)
exact()
start({ { 0, 100, 29 }, { 0, 101, 30 } })
view.now = 1
play.update(view)
assert(view.game.ground[101] == 29 and not view.checkpointCache)
play.act(view, 3)
play.saveStep(view)
exact()
start({ { 0, 100, rules.SHOVEY_DOG } })
play.update(view)
view.now = view.effects.nextAnimal
play.update(view)
assert(view.game.ground[100] == 0 and not view.checkpointCache)
play.act(view, 3)
disk.refuse = true
play.saveStep(view)
assert(view.checkpointPending)
disk.refuse = false
play.save(view)
exact()
-- A browser writes the position and its route in two frames.
start({ { 0, 14, 9 }, { 0, 15, 0 }, { 0, 18, 7 } })
play.act(view, 2)
play.saveStep(view, true)
assert(view.proofDue and view.checkpointPending)
play.saveStep(view, true)
assert(not view.proofDue and not view.checkpointPending)
exact()
-- An action between the two starts the save again.
play.act(view, 0)
play.saveStep(view, true)
play.act(view, 0)
assert(not view.proofDue and view.saveDue)
play.saveStep(view, true)
play.saveStep(view, true)
exact()
-- Reload the same map into the same game table with fresh layer tables.
assert(engine.ShoveyLoad(view.campaign, view.game, 1))
play.save(view)
exact()
print("Checkpoint bytes matched pushes, queued walks, slides, block and animal ticks, retry and reload")
-- No further input or focus change should be needed to save an ordinary step.
local write = disk.write
for _, blocked in ipairs({ "local.campaign", "local.path.meta" }) do
  start()
  local attempts = 0
  local function refuse(name, text)
    if name == blocked then attempts = attempts + 1; return false end
    return write(name, text)
  end
  disk.write, love.filesystem.write = refuse, refuse
  play.act(view, 3)
  for i = 0, 119 do view.now = i / 60; play.saveStep(view) end
  assert(view.checkpointPending and view.saveFailed)
  disk.write, love.filesystem.write = write, write
  view.now = 2
  play.saveStep(view)
  print("Ordinary step retries", blocked, attempts, "still pending", view.checkpointPending)
  assert(not view.checkpointPending and attempts == 2)
  exact()
  local writes = disk.writes
  for i = 1, 120 do view.now = 2 + i / 60; play.saveStep(view) end
  assert(writes == disk.writes)
end
-- A changed floor or decoration adds scenery after the ordinary cell bytes.
-- A later push can update just its cells without losing the scenery.
for _, version in ipairs({ "P2", "P3" }) do
  start({ { 0, 14, 9 }, { 0, 15, 0 }, { 0, 18, 7 } })
  local game = view.game
  game.tiles[101] = 57
  if version == "P3" then game.decorations[111] = 58 end
  view.checkpointCache = nil
  play.save(view)
  local cache = view.checkpointCache
  assert(cache.version == version)
  play.act(view, 2)
  play.finishStep(view)
  assert(view.game.objects[15] == 9 and view.checkpointCache == cache, version .. " rebuilt after push")
  play.saveStep(view)
  exact()
  local saved = engine.ShoveySave(view.campaign, view.game, cache)
  local restored = {}
  assert(engine.ShoveyRestore(view.campaign, restored, saved), "failed restore " .. version .. " " .. #saved)
  assert(rules.ShoveySameCells(restored, view.game))
  local before = rules.ShoveyCopy(view.game)
  view.game.tiles[101], view.game.decorations[111] = 0, 0
  assert(not engine.ShoveySaveChanges(cache, view.game, rules.ShoveyChanges(before, view.game)))
end
-- P2 inherits the original decorations. Clearing either boundary must survive reload.
for _, at in ipairs({ 0, 239 }) do
  local campaign = { count = 1, boards = { fixture.map({ { 2, at, 58 } }) } }
  local game, restored = {}, {}
  assert(engine.ShoveyLoad(campaign, game, 1) and game.decorations[at] == 58)
  local initial = engine.ShoveySave(campaign, game)
  assert(initial:sub(1, 2) == "P1")
  local checkActors, scans = rules.ShoveyCheckActors, 0
  rules.ShoveyCheckActors = function(board)
    scans = scans + 1
    checkActors(board)
  end
  assert(engine.ShoveyRestore(campaign, restored, initial))
  rules.ShoveyCheckActors = checkActors
  assert(scans == 1 and restored.decorations[at] == 58)
  game.decorations[at] = 0
  local saved = engine.ShoveySave(campaign, game)
  assert(saved:sub(1, 2) == "P3")
  assert(engine.ShoveyRestore(campaign, restored, saved))
  assert(rules.ShoveySameCells(game, restored), "cleared decoration returned on reload")
  assert(engine.ShoveySave(campaign, restored) == saved)
  campaign.boards[1] = fixture.map()
  assert(engine.ShoveyRestore(campaign, restored, initial) and restored.decorations[at] == 0)
end
-- A near match for a blank cell still has to pass all three byte checks.
do
  local campaign = { count = 1, boards = { fixture.map() } }
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, 1))
  local saved = engine.ShoveySave(campaign, game)
  for _, at in ipairs({ 0, 239 }) do
    local offset = 32 + at * 6
    for _, field in ipairs({ "000004", "ff0004", "00ff04", "000005", "00000x" }) do
      local text = saved:sub(1, offset) .. field .. saved:sub(offset + 7)
      local restored = {}
      assert(engine.ShoveyRestore(campaign, restored, text) == (field == "000004"), field)
      if field == "000004" then assert(engine.ShoveySave(campaign, restored) == text) end
    end
  end
end
-- Play the matched route through the winning checkpoint. Only the owner
-- can need JSON escaping in metadata produced by the checkpoint writer.
local paths = require("../game/play/completion_path")
local campaign = require("./test_support").campaign()
local route, owner = campaign.solutions[1], 'local"guest\test'
assert(#route == 51)
disk = fixture.new()
love.filesystem.write = disk.write
view.campaign, view.progress = campaign, progress.ShoveyProgressNew()
view.completionPath, view.game = fixture.start(disk, 1, campaign.boards[1], owner)
local quote, scanned = paths.quote, 0
paths.quote = function(value)
  if #value >= 1440 then scanned = scanned + #value end
  return quote(value)
end
local expected, reference = fixture.start(fixture.new(), 1, campaign.boards[1], owner)
local replay = require("../game/puzzle/level_replay")
local neighbor, frames = rules.ShoveyNeighbor, replay.frames
local walks, lookups, replays = 0, 0, 0
for i = 0, #route do
  if i == 0 then play.save(view) else
    local action = route:sub(i, i)
    local direction = tonumber(action)
    reference = fixture.act(expected, reference, action)
    if rules.ShoveyPlainWalk(view.game, direction) then
      walks = walks + 1
      rules.ShoveyNeighbor = function(at, side) lookups = lookups + 1; return neighbor(at, side) end
      replay.frames = function(game, side) replays = replays + 1; return frames(game, side) end
    end
    local cache = view.checkpointCache
    play.act(view, direction)
    if i == #route then
      assert(view.game.won and cache and view.checkpointCache == cache and not view.saveDue)
      exact()
    end
    rules.ShoveyNeighbor, replay.frames = neighbor, frames
    assert(view.completionPath.trace == expected.trace)
    assert(engine.ShoveySave(campaign, view.game) == engine.ShoveySave(campaign, reference))
    play.saveStep(view)
  end
  exact()
  if i == 50 then
    print("Campaign and proof writes for initial checkpoint and 50 walks", disk.writes)
    assert(disk.writes == 102)
  end
  local saved = paths.new(disk)
  assert(saved:restore(view.game) and saved.owner == owner and saved.map == campaign.boards[1])
  assert(saved.actions == route:sub(1, i) and saved.trace == view.completionPath.trace)
end
print("Plain steps, neighbor checks and frame replays", walks, lookups, replays)
assert(walks > 0 and lookups == walks and replays == 0)
paths.quote = quote
assert(view.game.won and view.game.player == 226 and disk.calls == 1 and disk.submitted.expected_owner == owner)
print("Bytes of map and checkpoint scanned for escaping on the 51-move route", scanned)
assert(scanned == 0)
-- A long campaign should not rebuild the progress header on every step.
local shared = require("../game/profile/shared_progress")
view.progress = progress.ShoveyProgressNew()
view.progress.completed[499] = true
start()
local rep, rebuilt = string.rep, 0
string.rep = function(text, count)
  if text == "0" and count == 501 then rebuilt = rebuilt + 1 end
  return rep(text, count)
end
for i = 1, 50 do
  play.act(view, i % 2 == 1 and 3 or 1)
  play.saveStep(view)
end
string.rep = rep
exact()
local sub, digits = string.sub, 0
string.sub = function(text, first, last)
  if text == disk.records["local.campaign"] and first == last and first >= 7 and first <= 1006 then digits = digits + 1 end
  return sub(text, first, last)
end
local restored = progress.ShoveyCampaignRestore(view.campaign, disk.records["local.campaign"])
string.sub = sub
assert(restored.completed[499] and not restored.completed[1])
print("Repeated progress encodings and single-mark slices on restore", rebuilt, digits)
assert(rebuilt == 0 and digits == 0)
assert(shared.restore(view.progress, { unlocked = 1, completed = "001" }, 175))
play.save(view)
exact()
view.progress.unlocked = 4
play.save(view)
exact()
view.progress = progress.ShoveyProgressNew()
play.save(view)
exact()
-- A board's mark worked out in parts is the one a save writes.
do
  local campaign, state, parts = require("./test_support").campaign(), {}, 0
  while not progress.ShoveyMarkPart(campaign, 1, state) do parts = parts + 1 end
  local known = campaign.boardMarks[1].mark
  campaign.boardMarks = nil
  assert(parts > 1 and known == progress.ShoveyBoardMark(campaign, 1))
end
os.exit(0)
