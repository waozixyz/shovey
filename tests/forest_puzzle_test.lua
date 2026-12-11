local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local campaign = fixture.campaign()
local guide = require("../game/guide/guide")

-- The hive is a movable spatial key, independent of clocks and animal ticks.

for side = 0, 3 do
  local game = fixture.board(100, 1)
  local swarm = rules.ShoveyNeighbor(100, side)
  game.ground[swarm] = rules.SHOVEY_BEES
  assert(not rules.ShoveyMove(game, side), "unattended swarm blocks Shovey")
  assert(not rules.ShoveyFloorAllows(game, swarm, 9), "unattended swarm blocks crates")
  local hive = rules.ShoveyNeighbor(swarm, side)
  game.objects[hive] = rules.SHOVEY_HIVE
  assert(rules.ShoveyMove(game, side), "cardinal hive calms swarm in every direction")
  assert(rules.ShoveyFloorAllows(game, swarm, 9), "calm swarm admits pushed pieces")
  assert(not rules.ShoveyFloorAllows(game, swarm, rules.SHOVEY_HIVE), "hive parks beside swarm, never on it")
  local before = rules.ShoveyCopy(game)
  assert(not rules.ShoveyTick(game), "swarm and hive never wander on timer ticks")
  assert(game.player == before.player and game.ground[swarm] == rules.SHOVEY_BEES and game.objects[hive] == rules.SHOVEY_HIVE, "tick keeps puzzle unchanged")
  game.objects[hive] = 0
  assert(not rules.ShoveyFloorAllows(game, swarm, 10), "moving hive away blocks passage again")
end
local game = fixture.board(100, 1)
game.ground[101] = rules.SHOVEY_BEES
game.objects[114] = rules.SHOVEY_HIVE
assert(not rules.ShoveyMove(game, 2), "diagonal hive does not calm bees")
game.objects[114] = 9
game.objects[102] = 9
assert(not rules.ShoveyMove(game, 2), "ordinary crates cannot calm bees")
game = fixture.board(99, 1)
game.objects[100] = 9
game.ground[101] = rules.SHOVEY_BEES
assert(not rules.ShoveyMove(game, 2), "crate cannot be pushed into unattended swarm")
game.objects[89] = rules.SHOVEY_HIVE
assert(rules.ShoveyMove(game, 2) and game.objects[101] == 9, "parked hive opens a crate crossing")
game = fixture.board(100, 1)
game.objects[101] = rules.SHOVEY_HIVE
game.ground[102] = 64
assert(not rules.ShoveyMove(game, 2) and game.objects[101] == rules.SHOVEY_HIVE and game.ground[102] == 64, "hives do not make water bridges")
game.ground[102] = 18
assert(rules.ShoveyMove(game, 2) and rules.ShoveyRemaining(game) == 1, "hive does not satisfy a crate goal")
game.ground[103] = rules.SHOVEY_BEES
local saved = engine.ShoveySave(campaign, game)
local restored = {}
assert(engine.ShoveyRestore(campaign, restored, saved), "bee and hive position restores")
assert(restored.objects[102] == rules.SHOVEY_HIVE and restored.ground[103] == rules.SHOVEY_BEES and rules.ShoveyBeesCalm(restored, 103), "save preserves calm adjacency")
-- Undo is a full board snapshot, including both kinds and their position.
local undo = rules.ShoveyCopy(game)
assert(rules.ShoveyMove(game, 0), "can leave parked hive")
game = undo
assert(game.player == undo.player and game.objects[102] == rules.SHOVEY_HIVE, "snapshot restores parked hive")
-- The animated player path uses the same push rule as the solver.
game = fixture.board(100, 1)
game.objects[101] = rules.SHOVEY_HIVE
local frames = {}
local count = rules.ShoveyMoveFrames(game, 2, frames)
assert(count > 0, "animated hive push produces frames")
if count > 0 then assert(frames[count].objects[102] == rules.SHOVEY_HIVE and frames[count].player == 101, "animated hive push matches plain move") end
assert(rules.ShoveyCellKind(rules.SHOVEY_BEES) and rules.ShoveyCellKind(rules.SHOVEY_HIVE), "new board kinds load")
assert(guide.kind(rules.SHOVEY_HIVE) == 31 and guide.kind(rules.SHOVEY_BEES) == 31,
  "both pieces introduce the hive rule")
local encoded = guide.encode({ [31] = true })
assert(encoded == "G180000000" and guide.decode(encoded)[31], "bee introduction survives in the G1 guide record")
print("Forest puzzle: cardinal hive, blocked swarm, push restrictions, saves and snapshots passed")
