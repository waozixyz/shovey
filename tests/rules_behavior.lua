local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local replay = require("../game/puzzle/level_replay")

-- Check all four edges, including moves that land on cell zero.
for at = 0, 239 do
  local x, y = at % 12, math.floor(at / 12)
  assert(rules.ShoveyNeighbor(at, 0) == (x == 0 and -1 or at - 1))
  assert(rules.ShoveyNeighbor(at, 1) == (y == 0 and -1 or at - 12))
  assert(rules.ShoveyNeighbor(at, 2) == (x == 11 and -1 or at + 1))
  assert(rules.ShoveyNeighbor(at, 3) == (y == 19 and -1 or at + 12))
end
for direction = 0, 3 do
  assert(rules.ShoveyNeighbor(-1, direction) == -1)
  assert(rules.ShoveyNeighbor(240, direction) == -1)
end
assert(rules.ShoveyNeighbor(12, -1) == -1 and rules.ShoveyNeighbor(12, 4) == -1)

-- A push on plain floor changes only colour blocks. An occupied destination
-- rejects even a bomb or a floating crate before it can change the terrain.
do
  local game = fixture.board(12)
  rules.ShoveyCheckActors(game)
  local cycle = { [36] = 37, [37] = 38, [38] = 36, [53] = 54, [54] = 55, [55] = 53 }
  for object = 0, rules.SHOVEY_LAST_KIND do
    game.objects[13], game.objects[14] = object, 0
    local cells = assert(rules.ShoveyPushCells(game, 2, {}))
    assert(#cells == (object == 0 and 0 or object == 19 and 5 or 2))
    if object ~= 0 then assert(cells[1] == 13 and cells[2] == 14) end
    local moves = rules.ShoveyMovable(object) and object ~= 40
    assert(rules.ShoveyPush(game, 13, 2) == moves)
    assert(game.objects[13] == (moves and 0 or object))
    assert(game.objects[14] == (moves and (cycle[object] or object) or 0))
  end
  for _, pair in ipairs({ {9, 64}, {rules.SHOVEY_BOMB, rules.SHOVEY_CRACKED_WALL} }) do
    game.objects[13], game.objects[14], game.ground[14] = pair[1], 9, pair[2]
    assert(not rules.ShoveyPush(game, 13, 2))
    assert(game.objects[13] == pair[1] and game.objects[14] == 9 and game.ground[14] == pair[2])
  end
end

-- Gate sprites in any layer can change even on an otherwise plain walk.
do
  local game = fixture.board(12)
  rules.ShoveyCheckActors(game)
  for _, layer in ipairs({game.tiles, game.decorations, game.objects}) do
    for at = 12, 13 do
      if layer ~= game.objects or at == 12 then
        for kind = 0, rules.SHOVEY_LAST_KIND do
          layer[at] = kind
          assert(rules.ShoveyPlainWalk(game, 2) == (rules.ShoveyGateColor(kind) < 0))
        end
        layer[at] = 0
      end
    end
  end
end

-- A mixed group switches off together, leaving other colours alone.
for color = 0, 3 do
  local board = fixture.board(12)
  local off = ({ [0] = 93, 108, 111, 114 })[color]
  local other = color == 0 and 109 or 94
  board.ground[0], board.ground[1], board.ground[239] = off, other, off + 1
  assert(rules.ShoveyLeversActive(board, color))
  rules.ShoveyToggleLevers(board, color)
  assert(not rules.ShoveyLeversActive(board, color))
  assert(board.ground[0] == off and board.ground[239] == off and board.ground[1] == other)
  rules.ShoveyToggleLevers(board, color)
  assert(board.ground[0] == off + 1 and board.ground[239] == off + 1 and board.ground[1] == other)
end

-- Portals choose the first free exit in column order, including the last row.
do
  local board = fixture.board(12)
  board.ground[13], board.ground[228], board.ground[1], board.ground[239] = 8, 8, 8, 8
  for _, exit in ipairs({228, 1, 239, 13}) do
    board.player = 12
    assert(rules.ShoveyMove(board, 2) and board.player == exit)
    board.objects[exit] = 19
  end
  assert(board.teleports == 3)
end

local campaign = fixture.campaign()
local board, actions = campaign.boards[1], campaign.solutions[1]
local game = {}
assert(rules.ShoveyLoadData(game, 1, board))
local start = game.player
local trace = { string.format("%02x", start) }
for index = 1, #actions do
  local action = string.sub(actions, index, index)
  local previous = rules.ShoveyCopy(game)
  local frames
  if action == "t" or action == "f" then
    replay.action(game, action)
    frames = { game }
  else
    frames = replay.frames(game, tonumber(action))
  end
  for _, frame in ipairs(frames) do
    local entrance = rules.ShoveyNeighbor(previous.player, frame.direction)
    if frame.teleports > previous.teleports and entrance >= 0 and
      (previous.ground[entrance] == 8 or rules.ShoveyColorPortal(previous.ground[entrance])) then
      trace[#trace + 1] = string.format("%02x", entrance)
      trace[#trace + 1] = string.format("%02x", frame.player)
    elseif frame.player ~= previous.player then
      trace[#trace + 1] = string.format("%02x", frame.player)
    end
    previous = frame
  end
  game = frames[#frames]
end

local verify, proof = replay.ShoveyRulesVerify, table.concat(trace)
assert(game.won and not game.lost, "first-level route wins")
assert(verify(1, board, actions, proof, game.moves), "canonical proof verifies")
assert(not verify(1, board, actions, proof, game.moves + 1), "incorrect move count is rejected")
assert(not verify(1, board, actions, string.sub(proof, 1, -3), game.moves), "truncated proof is rejected")
assert(#trace >= 3, "first-level route includes a trace to tamper with")
local altered = string.sub(proof, 1, 2) .. (string.sub(proof, 3, 3) == "0" and "1" or "0") .. string.sub(proof, 4)
assert(not verify(1, board, actions, altered, game.moves), "incorrect trace is rejected")
local offset = start * 2 + 1
altered = string.sub(board, 1, offset - 1) .. (string.sub(board, offset, offset) == "0" and "1" or "0") ..
  string.sub(board, offset + 1)
assert(not verify(1, altered, actions, proof, game.moves), "altered starting board is rejected")
print("Rules: canonical route proof, move count, trace and start-board validation passed")

-- Every ground kind must agree with the actor index, including gaps between animals.
do
  local sample = fixture.board(13)
  local last = rules.SHOVEY_CELLS - 1
  for kind = 0, rules.SHOVEY_LAST_KIND do
    sample.ground[0], sample.ground[last] = kind, kind
    rules.ShoveyCheckActors(sample)
    assert(sample.noAnimals == not rules.ShoveyAnimal(kind))
    assert(sample.noShooters == not rules.ShoveyShooter(kind))
    assert(sample.shooters == (rules.ShoveyShooter(kind) and string.char(0, last) or ""))
    assert(sample.noCrackedWalls == (kind ~= rules.SHOVEY_CRACKED_WALL))
  end
end

-- Reusing a board or restoring a checkpoint must replace both absence flags.
-- The shadow moves left on the first step and meets the player on the second.
local engine = require("../game/puzzle/engine")
local empty = fixture.hex({ [13] = 10 })
local actors = fixture.hex({ [13] = 10, [17] = 40, [100] = rules.SHOVEY_SHOOTER_RIGHT })
local reused = {}
assert(rules.ShoveyLoadData(reused, 1, empty))
assert(reused.noShadow and reused.noShooters)
assert(rules.ShoveyLoadData(reused, 1, actors))
local copy = rules.ShoveyCopy(reused)
assert(rules.ShoveyMove(copy, 2) and copy.objects[16] == 40 and copy.light_from[100] == 1)
assert(reused.objects[17] == 40 and reused.light_from[100] == 4)
local checkpoint = engine.ShoveySave(campaign, copy)
assert(rules.ShoveyLoadData(reused, 1, empty))
assert(engine.ShoveyRestore(campaign, reused, checkpoint))
assert(rules.ShoveyMove(reused, 2) and reused.objects[15] == 0 and reused.objects[16] == 0)
assert(reused.light_from[100] == 2)
assert(rules.ShoveyLoadData(copy, 1, empty))
assert(engine.ShoveyRestore(campaign, reused, engine.ShoveySave(campaign, copy)))
assert(reused.noShadow and reused.noShooters)
-- A shadow on the landing cell can move through the player. A blocked
-- push must leave both actors and the shooter's clock alone.
do
  local game = fixture.board(12)
  game.objects[13], game.ground[100] = 40, rules.SHOVEY_SHOOTER_RIGHT
  rules.ShoveyCheckActors(game)
  assert(rules.ShoveyMove(game, 2) and game.player == 13 and game.shadow == 12)
  game.objects[14], game.objects[15] = 9, 9
  local phase = game.light_from[100]
  assert(not rules.ShoveyMove(game, 2) and game.shadow == 12 and game.light_from[100] == phase)
end
-- Cell zero is a valid shadow position. A second shadow can become first
-- in board order as soon as the leading one moves down a row.
do
  local board = fixture.board(100)
  board.objects[0] = 40
  rules.ShoveyCheckActors(board)
  rules.ShoveyShadowAdvance(board, 2)
  assert(board.objects[0] == 40)
  rules.ShoveyShadowAdvance(board, 0)
  assert(board.objects[0] == 0 and board.objects[1] == 40)
  board.objects[2] = 40
  rules.ShoveyCheckActors(board)
  rules.ShoveyShadowAdvance(board, 1)
  assert(board.objects[13] == 40 and board.objects[2] == 40)
  rules.ShoveyShadowAdvance(board, 0)
  assert(board.objects[2] == 0 and board.objects[3] == 40 and board.objects[13] == 40)
  board.player = 4
  rules.ShoveyShadowAdvance(board, 0)
  rules.ShoveyShadowAdvance(board, 0)
  assert(board.objects[4] == 0 and board.objects[14] == 40)
end
print("Rules: shadow and shooter behavior survives board reuse, copy and restore")

-- The public step and move APIs always return booleans, including when a
-- successful step can continue across ice or stops against a wall.
for _, advance in ipairs({ rules.ShoveyStep, rules.ShoveyMove }) do
  local board = {}
  assert(rules.ShoveyLoadData(board, 1, empty))
  board.ground[14], board.ground[15] = rules.SHOVEY_ICE, 12
  assert(advance(board, 2) == true and board.player == 14)
  assert(advance(board, 2) == false and board.player == 14)
  assert(advance(board, 0) == true and board.player == 13)
end

-- Arrow entry depends on the current direction, even on repeated attempts.
for arrow = 0, 3 do
  for direction = 0, 3 do
    local board = fixture.board(13)
    board.ground[rules.ShoveyNeighbor(13, direction)] = 66 + arrow
    assert(rules.ShoveyMove(board, direction) == (direction == arrow))
    local push = fixture.board(65)
    local from = rules.ShoveyNeighbor(65, direction)
    local to = rules.ShoveyNeighbor(from, direction)
    push.objects[from], push.ground[to] = 9, 66 + arrow
    assert(rules.ShoveyCanEnter(push, to, 9))
    assert(rules.ShoveyMove(push, direction) == (direction == arrow))
    assert(push.objects[to] == (direction == arrow and 9 or 0))
    assert(rules.ShoveyFloorAllows(push, to, 9))
  end
end

-- Crossing plain floor must preserve every combination of powers. The
-- wall limits slides, and reverse changes the input needed to move right.
for powers = 0, 31 do
  local board = {}
  assert(rules.ShoveyLoadData(board, 1, empty))
  board.ground[16], board.powers = 12, powers
  local direction = bit.band(powers, rules.SHOVEY_REVERSE) == 0 and 2 or 0
  local sliding = bit.band(powers, rules.SHOVEY_SLIDE) ~= 0
  local trail = bit.band(powers, rules.SHOVEY_TRAIL) ~= 0
  local frames = {}
  local count = rules.ShoveyMoveFrames(board, direction, frames)
  assert(count == (sliding and 2 or 1))
  assert(rules.ShoveyMove(board, direction) and board.player == 13 + count)
  assert(board.powers == powers and board.moves == count)
  assert(board.ground[14] == (trail and 11 or 0))
  assert(board.ground[15] == (trail and sliding and 11 or 0))
  assert(engine.ShoveySave(campaign, board) == engine.ShoveySave(campaign, frames[count]))
end

-- Crossing a button, goal, paint or ball pit leaves it intact. Sliding
-- through one still stops at a wall, and leaving a cracked tile breaks it.
for _, kind in ipairs({ 13, 18, 15, 4, 39, 57, rules.SHOVEY_CRACKED_FLOOR }) do
  for _, power in ipairs({ 0, rules.SHOVEY_SLIDE }) do
    local board = fixture.board(13)
    board.ground[14], board.ground[16], board.powers = kind, 12, power
    assert(rules.ShoveyMove(board, 2) and board.player == (power == 0 and 14 or 15))
    local broken = power ~= 0 and kind == rules.SHOVEY_CRACKED_FLOOR
    assert(board.ground[14] == (broken and rules.SHOVEY_PIT or kind))
  end
end

-- Ice carries the player onto plain floor. Slide power carries the player
-- across that floor too. The last frame must match direct play in both cases.
for _, power in ipairs({ 0, rules.SHOVEY_SLIDE }) do
  local board = {}
  assert(rules.ShoveyLoadData(board, 1, empty))
  board.ground[14], board.ground[17], board.powers = rules.SHOVEY_ICE, 12, power
  local frames, slide = {}, {}
  assert(rules.ShoveyMoveFrames(board, 2, frames, nil, false, slide) == 2)
  assert(frames[2].player == 15 and slide.done == (power == 0))
  while not slide.done do rules.ShoveySlideOn(slide) end
  assert(rules.ShoveyMove(board, 2) and board.player == (power == 0 and 15 or 16))
  assert(engine.ShoveySave(campaign, board) == engine.ShoveySave(campaign, slide.last))
end

-- A trail picked up during a slide applies on the next landing.
do
  local game, frames = fixture.board(13), {}
  game.powers, game.ground[14], game.ground[16] = rules.SHOVEY_SLIDE, 11, 12
  assert(rules.ShoveyMoveFrames(game, 2, frames) == 2)
  assert(frames[1].ground[15] == 0 and frames[2].ground[15] == 11)
  assert(rules.ShoveyMove(game, 2) and game.player == 15 and game.ground[15] == 11)
  assert(game.powers == rules.SHOVEY_SLIDE + rules.SHOVEY_TRAIL)
  assert(engine.ShoveySave(campaign, game) == engine.ShoveySave(campaign, frames[2]))
end

-- A crate on ice moves one cell or blocks the step entirely. Neither
-- slide power nor the next ice tile may carry the player past the crate.
for _, power in ipairs({ 0, rules.SHOVEY_SLIDE }) do
  for _, blocked in ipairs({ false, true }) do
    local board, frames = {}, {}
    assert(rules.ShoveyLoadData(board, 1, empty))
    board.ground[14], board.ground[15] = rules.SHOVEY_ICE, rules.SHOVEY_ICE
    board.objects[14], board.objects[15], board.powers = 9, blocked and 9 or 0, power
    assert(rules.ShoveyMoveFrames(board, 2, frames) == (blocked and 0 or 1))
    assert(rules.ShoveyMove(board, 2) == (not blocked))
    assert(board.player == (blocked and 13 or 14) and board.moves == (blocked and 0 or 1))
    assert(board.objects[14] == (blocked and 9 or 0) and board.objects[15] == 9)
    if not blocked then
      assert(engine.ShoveySave(campaign, board) == engine.ShoveySave(campaign, frames[1]))
    end
  end
end

-- A slide stops on the very step that pushes a crate or toggles a lever.
-- Animated play must record the same stopping point as a direct move.
for _, kind in ipairs({ 9, rules.SHOVEY_LEVER }) do
  local startBoard = fixture.hex({ [13] = 10, [15] = kind })
  local startGame = {}
  assert(rules.ShoveyLoadData(startGame, 1, startBoard))
  startGame.powers = rules.SHOVEY_SLIDE
  local frames = {}
  assert(rules.ShoveyMoveFrames(startGame, 2, frames) == 2)
  assert(rules.ShoveyMove(startGame, 2))
  assert(startGame.player == (kind == 9 and 15 or 14) and startGame.moves == 2)
  assert(engine.ShoveySave(campaign, startGame) == engine.ShoveySave(campaign, frames[2]))
end
for _, level in ipairs({ 14, 130 }) do
  assert(engine.ShoveyLoad(campaign, reused, level))
  assert(reused.noBlocks == (level == 14) and reused.noAnimals == (level == 130))
  local restored = {}
  assert(engine.ShoveyRestore(campaign, restored, engine.ShoveySave(campaign, reused)))
  assert(restored.noBlocks == reused.noBlocks and restored.noAnimals == reused.noAnimals)
  assert(rules.ShoveyTick(reused) == rules.ShoveyTick(restored))
  assert(rules.ShoveySameCells(reused, restored))
end
print("Rules: slide stopping points and restored actor ticks passed")

-- Animal rolls must match unsigned 32-bit multiplication across limb and sign boundaries.
for _, pair in ipairs({
  { 0, 0 },
  { 1, 1753845952 },
  { 65535, 868931770 },
  { 65536, 3702500880 },
  { 2147483647, 2368339896 },
  { 2147483648, 3427483940 },
  { 4294967295, 1734902346 },
  { -1, 1734902346 },
  { -2147483648, 3427483940 },
}) do
  assert(rules.ShoveyAnimalMix(pair[1]) == pair[2])
end

-- Choose in direction order, reserving a turn back for a dead end.
do
  local animal = {}
  assert(rules.ShoveyLoadData(animal, 1, "0a" .. string.rep("00", 239)))
  local cells = { [0] = 12, 1, 14, 25 }
  for heading = 0, 4 do
    for mask = 0, 15 do
      local choices, back = {}, -1
      for side = 0, 3 do
        local open = bit.band(mask, 2 ^ side) ~= 0
        animal.objects[cells[side]] = open and 0 or 9
        if open then
          if heading < 4 and (side + 2) % 4 == heading then back = side
          else choices[#choices + 1] = side end
        end
      end
      if #choices == 0 and back >= 0 then choices[1] = back end
      for roll = 0, 3 do
        animal.ground[13], animal.light_from[13] = rules.SHOVEY_CHICKEN, heading
        local side = #choices > 0 and choices[1 + roll % #choices] or -1
        local to = rules.ShoveyAnimalStep(animal, 13, roll)
        assert(to == (cells[side] or -1))
        if to >= 0 then
          assert(animal.ground[to] == rules.SHOVEY_CHICKEN and animal.light_from[to] == side)
          animal.ground[to] = 0
        end
      end
    end
  end
end

-- Truncated bytes, uppercase and malformed pairs are not valid save data.
for value = 0, 255 do
  assert(rules.ShoveyByte("x" .. string.format("%02x", value), 1) == value)
end
for _, text in ipairs({ "", "0", "FF", "aG", "-1", " 0" }) do
  assert(rules.ShoveyByte(text, 0) == -1)
end
assert(rules.ShoveyByte("aa", -1) == -1)
local walk = {}
assert(rules.ShoveyLoadData(walk, 1, empty))
assert(rules.ShoveyMove(walk, 2) and walk.player == 14 and walk.moves == 1)
walk.ground[14] = rules.SHOVEY_CRACKED_FLOOR
assert(rules.ShoveyMove(walk, 2) and walk.ground[14] == rules.SHOVEY_PIT)
walk.powers = rules.SHOVEY_TRAIL
assert(rules.ShoveyMove(walk, 2) and walk.ground[16] == 11)

-- Both ends of the board survive indexing, copying and a fresh restore.
local edge = fixture.hex({ [13] = 10, [0] = rules.SHOVEY_SHOOTER_RIGHT,
  [rules.SHOVEY_CELLS - 1] = rules.SHOVEY_SHOOTER_LEFT })
assert(rules.ShoveyLoadData(reused, 1, edge))
local edgeCopy = rules.ShoveyCopy(reused)
assert(rules.ShoveyLoadData(reused, 1, actors))
assert(engine.ShoveyRestore(campaign, reused, engine.ShoveySave(campaign, edgeCopy)))
for _, current in ipairs({edgeCopy, reused}) do
  rules.ShoveyShootersStep(current)
  assert(current.light_from[0] == 1 and current.light_from[rules.SHOVEY_CELLS - 1] == 1)
  assert(current.light_from[100] == 4)
end

-- A forced rightward move must not tick the destination again. The trailing
-- block cannot enter a cell occupied at the start of this tick.
local tick = fixture.board(50, 1)
tick.ground[0], tick.ground[rules.SHOVEY_WIDTH] = rules.SHOVEY_CHICKEN, 12
tick.ground[20], tick.ground[21], tick.ground[22] = 29, 29, 30
tick.ground[32] = 30
tick.light_from[20], tick.light_from[21] = 2, 2
assert(rules.ShoveyTick(tick))
assert(tick.ground[1] == rules.SHOVEY_CHICKEN and tick.ground[0] == 0)
assert(tick.ground[20] == 29 and tick.ground[21] == 31 and tick.ground[22] == 29)

-- The first landing follows reversed input. Distant ice does not require
-- copying a board, and pushing on plain floor still stops at an obstacle.
local ice = fixture.hex({ [13] = 10, [14] = rules.SHOVEY_ICE, [15] = rules.SHOVEY_ICE })
assert(rules.ShoveyLoadData(reused, 1, ice))
reused.powers = rules.SHOVEY_REVERSE
local slide, changed = replay.frames(reused, 0)
assert(changed and #slide == 3 and slide[1].player == 14 and slide[3].player == 16)
assert(reused.player == 13)
local push = fixture.hex({ [13] = 10, [14] = 9, [16] = 12, [100] = rules.SHOVEY_ICE })
assert(rules.ShoveyLoadData(reused, 1, push))
local frames, pushed = replay.frames(reused, 2)
assert(pushed and #frames == 1 and frames[1] == reused and reused.objects[15] == 9)
assert(not rules.ShoveyMove(reused, 2) and reused.moves == 1 and reused.player == 14)

-- A level loaded a part at a time equals one loaded at once, or fails alike.
local function loadParts(level, data)
  local state, loaded, done = {}, {}, nil
  repeat done = rules.ShoveyLoadPart(state, loaded, level, data) until done ~= nil
  return done, loaded
end
-- The first chunk exposes cell zero before the next chunk starts.
do
  local state, loaded = {}, {}
  local pieces = "000a" .. string.rep("00", 238)
  local data = pieces .. "0c" .. string.rep("00", 239)
  assert(rules.ShoveyLoadPart(state, loaded, 1, data) == nil and state.at == 0)
  assert(rules.ShoveyLoadPart(state, loaded, 1, data) == nil and state.at == 16)
  assert(loaded.tiles[0] == 12 and loaded.ground[0] == 12 and loaded.player == 1)
  assert(loaded.tiles[15] == 0 and loaded.ground[15] == 0)
  assert(loaded.tiles[16] == nil and loaded.ground[16] == nil)
end
-- Keep actor order across the 16-cell boundary and clear stale flags on reuse.
do
  local pieces = "a90a" .. string.rep("00", 13) .. "28aa1d52" .. string.rep("00", 220) .. "ac"
  local ok, loaded = loadParts(1, pieces)
  assert(ok and loaded.shadow == 15 and not loaded.noShadow)
  assert(not loaded.noAnimals and not loaded.noBlocks and not loaded.noShooters)
  assert(loaded.shooters == string.char(0, 16, 239))
  assert(rules.ShoveyLoadData(loaded, 2, "0a" .. string.rep("00", 239)))
  assert(loaded.shadow == nil and loaded.noShadow and loaded.noShooters and loaded.shooters == "")
  assert(loaded.noAnimals and loaded.noBlocks and loaded.noCrackedWalls)
end
for level, data in ipairs(campaign.boards) do
  local whole = {}
  assert(rules.ShoveyLoadData(whole, level, data))
  local done, loaded = loadParts(level, data)
  assert(done)
  for key, value in pairs(whole) do
    if type(value) == "table" then
      for at = 0, rules.SHOVEY_CELLS - 1 do assert(loaded[key][at] == value[at], level .. " " .. key) end
    else assert(loaded[key] == value, level .. " " .. key) end
  end
  for key in pairs(loaded) do assert(whole[key] ~= nil, key) end
  -- Rebuild from the finished layers as a checkpoint restore would.
  rules.ShoveyCheckActors(whole)
  for _, key in ipairs({"shadow", "shooters", "noShadow", "noShooters", "noAnimals", "noBlocks", "noCrackedWalls"}) do
    assert(loaded[key] == whole[key], level .. " " .. key)
  end
end
for _, data in ipairs({ "", "0", "zz" .. string.sub(board, 3), string.rep("0", #board) }) do
  assert(not rules.ShoveyLoadData({}, 1, data) and loadParts(1, data) == false)
end

-- Cached empty cells and player starts can have identical visible layers.
-- Only absent layers get defaults. A bad byte in a present layer must fail.
do
  local empty = string.rep("00", 240)
  local pieces = "0a" .. string.rep("00", 238) .. "09"
  for _, data in ipairs({ pieces, pieces .. empty, pieces .. empty .. empty }) do
    local loaded = assert(rules.ShoveyReadLayers(data))
    assert(loaded.player == 0 and loaded.objects[239] == 9)
    local floors, objects = rules.ShoveyLevelKinds(data)
    assert(floors[0] and objects[0] and objects[9])
  end
  -- Each layer belongs to one board, even before the first move.
  local first = assert(rules.ShoveyReadLayers(pieces))
  for _, at in ipairs({0, 1, 238}) do
    first.objects[at] = 9
    assert(first.decorations[at] == 0)
    first.decorations[at], first.light_from[at] = 58, 1
  end
  local ok, fresh = loadParts(1, pieces)
  assert(ok)
  for _, at in ipairs({0, 1, 238}) do
    assert(fresh.objects[at] == 0 and fresh.decorations[at] == 0 and fresh.light_from[at] == 4)
    assert(first.objects[at] == 9 and first.decorations[at] == 58 and first.light_from[at] == 1)
  end
  -- Exercise the edges of eight-cell groups and sixteen-cell load steps.
  local middle = "00" .. "0a" .. string.rep("00", 238)
  for _, at in ipairs({0, 7, 8, 15, 16, 231, 232, 239}) do
    local function replace(layer, code)
      return layer:sub(1, at * 2) .. code .. layer:sub(at * 2 + 3)
    end
    local tiles = replace(empty, "0c")
    local plain = assert(rules.ShoveyReadLayers(middle .. tiles .. empty))
    assert(plain.tiles[at] == 12 and plain.ground[at] == 12)
    assert(rules.ShoveyReadLayers(replace(middle, "09") .. tiles .. empty).objects[at] == 9)
    assert(rules.ShoveyReadLayers(middle .. tiles .. replace(empty, "3a")).decorations[at] == 58)
    for _, code in ipairs({"0C", "zz", "ff"}) do
      for _, invalid in ipairs({ replace(middle, code) .. tiles .. empty,
          middle .. replace(empty, code) .. empty, middle .. tiles .. replace(empty, code) }) do
        assert(not rules.ShoveyReadLayers(invalid) and loadParts(1, invalid) == false)
      end
    end
  end
  local bad = string.sub(empty, 1, -3) .. "zz"
  for _, data in ipairs({ pieces .. bad, pieces .. bad .. empty, pieces .. empty .. bad }) do
    assert(not rules.ShoveyReadLayers(data) and loadParts(1, data) == false)
  end
end

-- Sweep all object kinds over every ground kind. A cell with two unfinished
-- objectives still counts once, and moving a piece can light a distant receiver.
local goals = fixture.board(0)
for at = 0, rules.SHOVEY_LAST_KIND do goals.ground[at] = at end
for shift = 0, rules.SHOVEY_LAST_KIND do
  for at = 0, rules.SHOVEY_LAST_KIND do
    goals.objects[at] = (at + shift) % (rules.SHOVEY_LAST_KIND + 1)
  end
  local expected = 0
  for at = 0, rules.SHOVEY_LAST_KIND do
    local ground, object = goals.ground[at], goals.objects[at]
    if rules.ShoveyBallColor(object) > 0 or object == 19 or object == 28 or object == 40 or
        ground == 21 or ground == 56 or ground == 29 or ground == 30 or
        (ground == 18 and not rules.ShoveyCrate(object)) or
        (rules.ShoveyColorGoal(ground) and not rules.ShoveyGoalDone(ground, object)) or
        (ground == rules.SHOVEY_LASER_RECEIVER and not rules.ShoveyLaserLit(goals, at)) then
      expected = expected + 1
    end
  end
  assert(rules.ShoveyReady(goals, shift) == (expected == 0))
  assert(rules.ShoveyRemaining(goals) == expected, "objective count at shift " .. shift)
end
-- Compare fixed obstacles, then change the controls without moving the ray.
do
  local game = fixture.board(0)
  for kind = 0, rules.SHOVEY_LAST_KIND do
    game.ground[13] = kind
    local blocked = kind == 12 or kind == 62 or kind == 63 or kind == 76 or (kind >= 95 and kind <= 98) or
      kind == rules.SHOVEY_CAVE_WALL or kind == 34 or rules.ShoveyBlockingDecoration(kind) or
      rules.ShoveyClosedDoor(kind) or rules.ShoveyLever(kind) or rules.ShoveyLaserEmitter(kind) or rules.ShoveyShooter(kind)
    if rules.ShoveyMossColor(kind) >= 0 then blocked = true end
    if rules.ShoveyGateColor(kind) >= 0 then blocked = not rules.ShoveyGateStartsOpen(kind) end
    assert(rules.ShoveyBeamStops(game, 13) == blocked)
    assert(rules.ShoveyEnemyShotStops(game, 13) == (blocked or kind == rules.SHOVEY_LASER_RECEIVER))
    game.objects[13] = 9
    assert(rules.ShoveyBeamStops(game, 13) and rules.ShoveyEnemyShotStops(game, 13))
    game.objects[13] = 0
  end
  game.ground[13], game.ground[14], game.objects[14] = 14, 13, 9
  assert(not rules.ShoveyBeamStops(game, 13) and not rules.ShoveyEnemyShotStops(game, 13))
  game.objects[14] = 0
  assert(rules.ShoveyBeamStops(game, 13) and rules.ShoveyEnemyShotStops(game, 13))
end
local beam = fixture.board(0)
beam.ground[13], beam.ground[15] = rules.SHOVEY_LASER_RIGHT, rules.SHOVEY_LASER_RECEIVER
assert(rules.ShoveyRemaining(beam) == 0)
beam.objects[14] = 9
assert(rules.ShoveyRemaining(beam) == 1)
local ready, receiver = rules.ShoveyReady(beam)
assert(not ready and receiver == 15)
beam.objects[14] = 0
assert(rules.ShoveyReady(beam, receiver), "moving a distant blocker clears the remembered receiver")
beam.objects[0] = 19
local stillReady, nextCell = rules.ShoveyReady(beam, receiver)
assert(not stillReady and nextCell == 0, "a different objective still blocks the exit")
local reads = 0
local sample = {}
assert(rules.ShoveyLoadData(sample, 107, campaign.boards[107]))
local objects = sample.objects
sample.objects = setmetatable({}, { __index = function(_, at)
  reads = reads + 1
  return objects[at]
end })
local complete, at = rules.ShoveyReady(sample)
assert(not complete and reads == at + 1 and reads < rules.SHOVEY_CELLS)
local first = reads
reads = 0
assert(not rules.ShoveyReady(sample, at) and reads == 1)
print("Level 107 objective reads on opening and recheck", first, reads)
print("Rules: objective counts agree across all ground and object kinds")
