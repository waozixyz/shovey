local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local campaign = fixture.campaign()
local guide = require("../game/guide/guide")

-- Interval-shooting enemies fire every 3 moves along their facing direction,
-- hit Shovey unless blocked, and survive saves, undo, replays and guide storage.

-- Shooters fire on every 3rd accepted move in each of the 4 cardinal directions.
for direction = 0, 3 do
  local shooter = 100
  local lane1 = rules.ShoveyNeighbor(shooter, direction)
  local lane2 = rules.ShoveyNeighbor(lane1, direction)
  local side = (direction + 1) % 4
  local alcove = rules.ShoveyNeighbor(lane2, side)
  local game = fixture.board(alcove, 1)
  game.ground[shooter] = rules.SHOVEY_SHOOTER_LEFT + direction
  game.light_from[shooter] = 4

  -- Move 1: step into the lane — shooter charges to phase 1, does not fire.
  assert(rules.ShoveyMove(game, (side + 2) % 4), "step into firing lane on move 1")
  assert(not game.lost and rules.ShoveyShooterPhase(game, shooter) == 1, "move 1 charges shooter to phase 1")

  -- Move 2: step closer along the lane — shooter charges to phase 2 (armed).
  assert(rules.ShoveyMove(game, (direction + 2) % 4), "step along firing lane on move 2")
  assert(not game.lost and rules.ShoveyShooterPhase(game, shooter) == 2, "move 2 arms shooter at phase 2")

  -- Move 3: stay in the lane by stepping back to lane2 — shooter fires and hits Shovey!
  local before_fire = rules.ShoveyCopy(game)
  assert(rules.ShoveyMove(game, direction), "move 3 accepted in firing lane")
  assert(game.lost and rules.ShoveyShooterPhase(game, shooter) == 0, "move 3 fires and hits Shovey in line of fire")
  assert(rules.ShoveyEvent(before_fire, game) == rules.SHOVEY_EVENT_LOST, "fatal enemy shot reports lost event")

  -- From the same armed state, stepping into the side alcove dodges the shot!
  local dodged = rules.ShoveyCopy(before_fire)
  assert(rules.ShoveyMove(dodged, side), "step into alcove on firing turn")
  assert(not dodged.lost and rules.ShoveyShooterPhase(dodged, shooter) == 0, "alcove dodges firing turn")
  assert(rules.ShoveyEvent(before_fire, dodged) == rules.SHOVEY_EVENT_SHOT, "dodged enemy shot reports shot event")
  rules.ShoveyCheckActors(before_fire)
  assert(rules.ShoveyEvent(before_fire, dodged) == rules.SHOVEY_EVENT_SHOT, "indexed shooter lost its shot sound")
end

-- A pushed piece (crate) blocks enemy shots and shields Shovey behind it.
local shield = fixture.board(104, 1)
shield.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
shield.light_from[100] = 2
shield.objects[102] = 9
assert(rules.ShoveyMove(shield, 0) and shield.player == 103 and not shield.lost, "crate shields Shovey from shooter")
assert(rules.ShoveyShooterPhase(shield, 100) == 0, "blocked shot still resets shooter phase")

-- Walls and closed gates stop enemy shots; open gates and water let shots pass.
local gate = fixture.board(103, 1)
gate.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
gate.ground[101] = rules.SHOVEY_GATE
gate.light_from[100] = 2
assert(rules.ShoveyMove(gate, 2) and not gate.lost, "closed gate blocks enemy shot")

local open_gate = fixture.board(103, 1)
open_gate.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
open_gate.ground[101] = rules.SHOVEY_OPEN_GATE
open_gate.ground[102] = 64
open_gate.light_from[100] = 2
assert(rules.ShoveyMove(open_gate, 2) and open_gate.lost, "enemy shot crosses open gate and water")

-- Levers and throwing advance shooter phase too.
local lever_game = fixture.board(102, 1)
lever_game.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
lever_game.ground[103] = rules.SHOVEY_LEVER
lever_game.light_from[100] = 2
assert(rules.ShoveyMove(lever_game, 2) and lever_game.lost, "lever toggle advances shooter and fires")

-- Shooter blocks movement and pushes.
local blocked = fixture.board(99, 1)
blocked.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
assert(not rules.ShoveyMove(blocked, 2) and blocked.player == 99, "cannot walk onto shooter")

-- Save/restore preserves shooter phase and kind.
local save_game = fixture.board(104, 1)
save_game.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
save_game.light_from[100] = 2
local saved = engine.ShoveySave(campaign, save_game)
local restored = {}
assert(engine.ShoveyRestore(campaign, restored, saved), "shooter state restores from save")
assert(restored.ground[100] == rules.SHOVEY_SHOOTER_RIGHT and rules.ShoveyShooterPhase(restored, 100) == 2, "save preserves shooter phase")

-- rules.ShoveyMoveFrames matches rules.ShoveyMove on shooter firing turns.
local framed = fixture.board(103, 1)
framed.ground[100] = rules.SHOVEY_SHOOTER_RIGHT
framed.light_from[100] = 2
local frames = {}
local count = rules.ShoveyMoveFrames(framed, 0, frames)
assert(count == 1 and frames[1].lost and rules.ShoveyShooterPhase(frames[1], 100) == 0, "animated move matches shooter firing")

-- Surrounded one-way trap portal: stepping into the decoy warps Shovey into a walled cell with no exit.
local trap = fixture.board(13, 1)
trap.ground[14] = 73
trap.ground[50] = 73
for side = 0, 3 do
  local wall = rules.ShoveyNeighbor(50, side)
  trap.ground[wall] = 12
end
assert(rules.ShoveyMove(trap, 2) and trap.player == 50 and trap.teleports == 1, "decoy portal warps into surrounded trap")
for side = 0, 3 do
  assert(not rules.ShoveyMove(trap, side), "completely surrounded trap portal has no way back")
end

-- Each redesigned campaign board exposes a reachable decoy, with the
-- destination visible but sealed away from its winning route.
local trap_routes = { "1222", "3332", "3333", "222222", "332" }
for index, path in ipairs(trap_routes) do
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, 88 + index), "redesigned campaign board loads")
  for at = 1, #path do
    assert(rules.ShoveyMove(game, tonumber(string.sub(path, at, at))), "decoy portal is reachable")
  end
  assert(game.player == 13 and game.teleports == 1 and not game.lost, "decoy reaches sealed destination")
  for side = 0, 3 do
    assert(not rules.ShoveyMove(game, side), "campaign trap has no return")
  end
end
for kind = rules.SHOVEY_SHOOTER_LEFT, rules.SHOVEY_SHOOTER_DOWN do
  assert(rules.ShoveyCellKind(kind), "shooter kind accepted by board loader")
  assert(guide.kind(kind) == 32, "shooter introduces shooter guide tip")
end
local encoded = guide.encode({ [0] = true, [32] = true })
assert(#encoded == 18 and string.sub(encoded, 1, 2) == "G2", "wide guide bit uses G2 format")
local seen = guide.decode(encoded)
assert(seen[0] and seen[32], "G2 guide restores home and shooter topics")
print("Shooter puzzle: 4-way interval firing, dodging, shielding, saves, trap portal and G2 guide passed")
