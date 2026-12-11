-- The former generated-C fixture, against the editor's current Lua model.
local model = require("../tools/editor/model")
local data = require("../tools/levels/authoring")
local host = require("../tools/editor/host")
local board = require("../game/play/shovey_board")
local rules = require("../game/puzzle/rules")
local root = assert(os.getenv("SHOVEY_EDITOR_TEST_ROOT"))
local mode = os.getenv("SHOVEY_EDITOR_TEST_MODE") or "basic"
local state = model:new(root, false, false)
local function change(hex, layer, at, kind)
  local source = assert(data.readBoard(hex))
  source[layer][at] = kind
  return data.hex(source)
end
local function kind(hex, layer, at) return assert(data.readBoard(hex))[layer][at] end
local function edit(layer, at, value) state:edited(change(state:hex(), layer, at, value)) end
local function finishAction()
  local deadline = os.time() + 30
  while state.actionJob and os.time() < deadline do state:pollJobs(); os.execute("sleep 0.01") end
  assert(not state.actionJob, state.actionMessage)
end
local function proposal(candidate, proofBoard, route, action, delay)
  assert(state:write(state:draft(nil, ".glm-result"), candidate))
  if route then assert(state:write(state:draft(nil, ".glm-proof"), proofBoard .. "\n" .. route))
  else state:remove(state:draft(nil, ".glm-proof")) end
  local output = os.tmpname()
  assert(data.write(output, "{}"))
  state.actionJob = { pid = host.spawn("sleep " .. (delay or "0.01")), output = output,
    place = state.current, hex = state:hex(), action = action or "glm" }
  assert(state.actionJob.pid >= 0)
  if not delay then finishAction() end
end
local facing = { direction = 1, moves = 0, powers = 0, ground = { [13] = 0 }, light_from = { [13] = 4 } }
assert(board.KindSprite(facing, 64, -1, 1792685443.5, false) == "water-floor-0")
assert(board.KindSprite(facing, 64, -1, 2147483648.5, false) == "water-floor-0")
assert(board.KindSprite(facing, 22, -1, 1792685443.5, false) == "sensor-4")
assert(board.PlayerSprite(facing, false) == "player-up" and board.PlayerSprite(facing, true) == "player-right")
for _, animal in ipairs({ { rules.SHOVEY_CHICKEN, "dog-" }, { rules.SHOVEY_TURTLE, "turtle-" },
  { rules.SHOVEY_CRAB, "crab-" }, { rules.SHOVEY_FISH, "fish-gold-0-" } }) do
  assert(board.KindSprite(facing, animal[1], 13, 0, false) == animal[2] .. "up")
  assert(board.KindSprite(facing, animal[1], 13, 0, true) == animal[2] .. "right")
end
facing.moves = 1
for direction, name in pairs({ [0] = "left", "up", "right", "down" }) do
  facing.direction, facing.light_from[13] = direction, direction
  assert(board.PlayerSprite(facing, true) == "player-" .. name)
  assert(board.KindSprite(facing, rules.SHOVEY_CHICKEN, 13, 0, true) == "dog-" .. name)
end
state:open(1)
assert(state:proven() and not state.wantCheck)
if mode == "status" then
  edit("ground", 14, 0); edit("ground", 15, 7)
  state.check, state.wantCheck = { state = "none", hex = state:hex() }, false
  state:rememberStatus(); state:open(2); state:open(1)
  assert(state.check.state == "none" and not state.wantCheck)
  local solver = state:read("build/shovey-solve-classic")
  assert(state:write("build/shovey-solve-classic", solver .. "updated-solver"))
  state:open(1)
  assert(not state.check and state.wantCheck)
  assert(state:write("build/shovey-solve-classic", solver))
  edit("decorations", 14, 57); assert(not state.check and state.wantCheck)
  edit("ground", 13, 0); state:startCheck()
  assert(state.check.state == "invalid" and not state.wantCheck)
  state:open(1); assert(state.check.state == "invalid" and not state.wantCheck)
  local pretty = change(state:hex(), "decorations", 14, 59)
  proposal(pretty, pretty, nil, "glm-prettify")
  assert(state:hex() == pretty and state.check.state == "invalid" and not state.wantCheck and not state:proven())
  local before = state:hex()
  proposal(change(before, "tiles", 15, 14), before, nil, "glm-prettify")
  assert(state:hex() == before)
  proposal(change(before, "ground", 15, 131), before, nil, "glm-prettify")
  assert(state:hex() == before)
elseif mode == "update" then
  local saved = state:hex()
  state.published[1], state.approved[1] = saved, saved
  local different = change(change(saved, "tiles", 13, 99), "decorations", 13, 57)
  state.published[1] = different
  assert(state:needsUpdate() and state:differenceCount() == 1)
  assert(state:differenceAt(13) and not state:differenceAt(14))
  state.published[1] = nil; assert(not state:needsUpdate() and state:differenceCount() == 0)
  state.published[1] = saved
  edit("ground", 14, 0); edit("ground", 15, 7)
  assert(state:updateAvailable() and not state:proven())
  state:action("update")
  assert(state.check.state == "running" and not state.actionJob)
  assert(not state:read(state:draft(nil, ".approval-request")))
  local started = state.check.started
  state:action("update"); assert(state.check.started == started)
  local deadline = os.time() + 15
  repeat state:update(0.05); os.execute("sleep 0.05") until state:proven() and not state.actionJob or os.time() > deadline
  finishAction()
  assert(state:proven() and state.saved[1] == state:hex())
  local requested = assert(state:read(state:draft(nil, ".approval-request")))
  assert(string.sub(requested, 1, 1440) == state:hex() and state:hex() ~= saved)
  state.published[1] = saved
  state.publication[1] = { board = saved, state = "publishing" }
  assert(state:updateAvailable())
  state.publication[1].board = state:hex(); assert(not state:updateAvailable())
else
  assert(state.levelCount == 2 and state.mappingOK and state:inGame(1) and not state:inGame(73))
  state:loadApprovals()
  assert(state.approved[21] and state.approved[22] and state.approved[23] and not state.approved[20] and not state.approved[24])
  for _, orientation in ipairs({ "portrait", "landscape" }) do
    assert(state:write("backup/editor-drafts/orientation", orientation))
    assert(model:new(root, false, false):read("backup/editor-drafts/orientation") == orientation)
  end
  local savedWin = state.saved[1]
  edit("ground", 14, 0)
  assert(not state:proven() and state:approvalAvailable())
  state:action("approve"); finishAction()
  assert(state.approved[1] == savedWin and kind(state:hex(), "ground", 14) == 0)
  state:remove(state:draft(nil, ".approved")); state:remove(state:draft(nil, ".approval-request"))
  state:remove(state:draft()); state:open(1)
  local original = kind(state:hex(), "decorations", 13)
  state:remember(); edit("decorations", 13, 57)
  assert(#state.history == 1)
  state:historyStep(false); assert(kind(state:hex(), "decorations", 13) == original)
  state:historyStep(true); assert(kind(state:hex(), "decorations", 13) == 57)
  state:reset(); assert(kind(state:hex(), "decorations", 13) == original)
  state:historyStep(false); assert(kind(state:hex(), "decorations", 13) == 57)
  state:reset()
  local beforeReset = state:hex()
  local reference = change(change(change(beforeReset, "ground", 15, 9), "tiles", 15, 99), "decorations", 15, 57)
  state.originals[1] = reference; state:reset(); assert(state:hex() == reference)
  state:historyStep(false); assert(state:hex() == beforeReset)
  state:historyStep(true); assert(state:hex() == reference)
  state:historyStep(false); state.originals[1] = nil
  state:startCheck(); assert(state:proven() and (not state.check or state.check.state ~= "running"))
  assert(state:paint(13, 512 + 57, 2, true)); state:startCheck()
  assert(state:proven() and state.route == "2" and state:save())
  state:open(2); state:open(1); assert(state:proven() and not state.wantCheck)
  state:action("approve"); finishAction(); assert(state.approved[1] == state:hex())
  state.published[1] = state.approved[1]
  assert(not state:approvalAvailable()); state:action("approve"); assert(not state.actionJob)
  state.actionMessage = "Update failed. Retry."; assert(not state:approvalAvailable())
  state.published[1] = nil; assert(state:approvalAvailable())
  state:action("approve"); finishAction()
  local approved = state.approved[1]
  state:remember(); edit("decorations", 13, 59)
  assert(state.approved[1] == approved and approved ~= state:hex())
  state:historyStep(false); assert(approved == state:hex())
  state:historyStep(true); state:startCheck(); assert(state:proven() and state:save())
  assert(state.approved[1] == approved and approved ~= state:hex())
  edit("ground", 14, 0); edit("ground", 15, 7); edit("tiles", 15, 0)
  state:startPlay(false); state:playAct("2"); state:playAct("2")
  assert(state.play.won and state:proven() and state.route == "22" and not state.wantCheck)
  state:stopPlay(); state:remove(state:draft(nil, ".proof")); state.route = nil
  assert(state:restoreRoute() and state.route == "22" and state:save())
  state:close(); state = model:new(root, false, false); state:open(1)
  assert(state:proven() and not state.wantCheck and state.route == "22")
  local before = state:hex()
  local candidate = change(before, "decorations", 15, 59)
  proposal(candidate, candidate, nil); assert(state:hex() == before)
  proposal(candidate, before, "22"); assert(state:hex() == before)
  proposal(candidate, candidate, "0"); assert(state:hex() == before and state:proven() and state.route == "22")
  proposal(candidate, candidate, "22", "fix")
  assert(state:hex() == candidate and state:proven() and not state.wantCheck and state.actionMessage == "Repair applied")
  state:historyStep(false); assert(state:hex() == before)
  state:historyStep(true); assert(state:hex() == candidate)
  proposal(before, before, "22", "glm", "0.2")
  state:pollJobs(); assert(state.actionJob, "Progress must not finish a running worker")
  edit("decorations", 14, 57); local stale = state:hex()
  finishAction(); assert(state:hex() == stale and state.actionMessage == "Level changed. Run GLM again.")
  state.actionMessage = "Variation applied"
  state:write("backup/editor-drafts/publish-status", "Published")
  state.pollAt = 0; state:update(0)
  assert(state.actionMessage == "Variation applied")
  for color = 0, 3 do
    assert(board.KindSprite(facing, rules.SHOVEY_OPEN_GATE + color, -1, 0, false) == (color == 0 and "gate-open" or "gate-open-" .. color - 1))
  end
  for _, material in ipairs({ 12, 14, 95, 96, 97, 98, 127, 128, 129, 130 }) do
    edit("ground", 26, 0); edit("tiles", 26, material)
    state:paint(26, rules.SHOVEY_DOOR, 2, true)
    assert(kind(state:hex(), "tiles", 26) == material)
    local opened = { ground = { [26] = rules.SHOVEY_DOOR_OPEN } }
    local floor = rules.ShoveyWallFloor(material)
    assert(board.KindSprite(opened, material, 26, 0, false) == board.KindSprite(opened, floor, 26, 0, false))
    state:paint(26, 9, 2, true); assert(kind(state:hex(), "tiles", 26) == 0)
  end
  for color = 0, 4 do
    local wall = color == 0 and 14 or rules.SHOVEY_MOSS_WALL + color - 1
    local button = color == 0 and 13 or rules.SHOVEY_MOSS_BUTTON + color - 1
    local moss = { ground = {}, objects = {}, tiles = {} }
    for at = 0, 239 do moss.ground[at], moss.objects[at], moss.tiles[at] = 0, 0, 0 end
    moss.ground[26], moss.ground[27], moss.objects[27] = wall, button, 9
    local sprite = color == 0 and "door-open" or "moss-lowered-" .. color - 1
    assert(board.KindSprite(moss, wall, 26, 0, false) == sprite and board.KindSprite(moss, wall, 26, 0, true) == sprite)
    moss.objects[27] = 0
    assert(board.KindSprite(moss, wall, -1, 0, false) == "tile-" .. wall)
    assert(board.KindSprite(moss, wall, 26, 0, false) == "wall-" .. wall .. "-0")
  end
end
state:close()
print("Developer editor " .. mode .. ": current Lua save, proof, worker and rendering regressions passed")
os.exit(0)
