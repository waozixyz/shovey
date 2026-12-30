local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local campaign = fixture.campaign()
local orientation = require("../game/ui/orientation")

local function Floor()
  local game = fixture.board(13)
  game.direction = 2
  return game
end

-- Landscape is only a presentation: every logical cell has exactly one
-- drawn place, and every drawn place maps back to the same logical cell.
local function OrientationChecks()
  local seen = {}
  for at = 0, orientation.BOARD_CELLS - 1 do
    local display = orientation.BoardDisplayIndex(at, true)
    if display < 0 or seen[display] or orientation.BoardLogicalIndex(display, true) ~= at then return 70 end
    seen[display] = true
    if orientation.BoardDisplayIndex(at, false) ~= at or orientation.BoardLogicalIndex(at, false) ~= at then return 71 end
  end
  if orientation.BoardDisplayIndex(11, true) ~= 0 or orientation.BoardLogicalIndex(0, true) ~= 11 then return 72 end
  if orientation.BoardDisplayIndex(228, true) ~= 239 or orientation.BoardLogicalIndex(239, true) ~= 228 then return 73 end
  -- Input uses visible directions, so logical right and up must land in the
  -- display places selected by visible up and left.
  local center = 117
  if orientation.BoardDisplayIndex((center + 1), true) ~= orientation.BoardDisplayIndex(center, true) - 20 then return 76 end
  if orientation.BoardDisplayIndex((center - 12), true) ~= orientation.BoardDisplayIndex(center, true) - 1 then return 77 end
  for direction = 0, 3 do
    if orientation.BoardEngineDirection(direction, true) ~= (direction + 1) % 4 then return 74 end
    if orientation.BoardEngineDirection(direction, false) ~= direction then return 75 end
  end
end

-- Every autonomous block gets one step per tick. Blocks that begin beside
-- one another are still occupied for that tick and cannot collide.
local function TickChecks()
  local game = Floor()
  for at = 26, 30 do game.ground[at] = 30 end
  game.ground[27] = 29; game.ground[29] = 29; game.light_from[27] = 2; game.light_from[29] = 2
  if not rules.ShoveyTick(game) or game.ground[27] ~= 31 or game.ground[28] ~= 29 or
  game.ground[29] ~= 31 or game.ground[30] ~= 29 then return 60 end

  game = Floor()
  for at = 26, 28 do game.ground[at] = 30 end
  game.ground[27] = 29; game.ground[28] = 29; game.light_from[27] = 2; game.light_from[28] = 2
  if not rules.ShoveyTick(game) or game.ground[27] ~= 29 or game.ground[28] ~= 31 then return 61 end
  if not rules.ShoveyTick(game) or game.ground[26] ~= 29 or game.ground[27] ~= 31 or game.ground[28] ~= 31 then return 62 end
end

-- One move (or a throw, for -1) and what it is heard as; -1 when nothing moved.
local function Heard(game, direction)
  local before = rules.ShoveyCopy(game)
  local moved = false
  if direction < 0 then moved = rules.ShoveyFire(game) else moved = rules.ShoveyMove(game, direction) end
  if not moved then return -1 end
  return rules.ShoveyEvent(before, game)
end

-- A plain step is quiet; pushes, pits, goals, pickups, doors, portals,
-- throws, a win and a loss are each heard as themselves.
local function EventChecks()
  local game = Floor()
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_NONE then return 40 end
  game = Floor(); game.objects[14] = 9
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_PUSH then return 41 end
  game = Floor(); game.objects[14] = 1; game.ground[15] = 4
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_PIT then return 42 end
  game = Floor(); game.objects[14] = 9; game.ground[15] = 18
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_GOAL then return 43 end
  game = Floor(); game.ground[14] = 33
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_PICKUP then return 44 end
  game = Floor(); game.ground[14] = 21; game.ground[50] = 21
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_PICKUP then return 45 end
  game = Floor(); game.keys = 1; game.ground[14] = 34
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_DOOR then return 46 end
  game = Floor(); game.objects[14] = 9; game.ground[15] = 13; game.ground[50] = 14
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_DOOR then return 47 end
  game = Floor(); game.ground[14] = 8; game.ground[74] = 8
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_TELEPORT then return 48 end
  game = Floor(); game.powers = rules.SHOVEY_AMMO
  if Heard(game, -1) ~= rules.SHOVEY_EVENT_SHOT then return 49 end
  game = Floor(); game.ground[14] = 7
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_WON then return 50 end
  game = Floor(); game.powers = rules.SHOVEY_CHARGED; game.ground[14] = 27
  if Heard(game, 2) ~= rules.SHOVEY_EVENT_LOST then return 51 end
  -- A wall is no move at all.
  game = Floor(); game.ground[14] = 12
  if Heard(game, 2) ~= -1 then return 52 end
end

-- The second palette keeps six logical colors across balls, pits and paint.
local function ColorChecks()
  for kind = 44, 46 do
    if rules.ShoveyBallColor(kind) ~= kind - 40 then return 80 end
  end
  for kind = 47, 49 do
    if rules.ShoveyPitColor(kind) ~= kind - 43 then return 81 end
  end
  for kind = 50, 52 do
    if rules.ShoveyPaintColor(kind) ~= kind - 46 then return 82 end
  end
  if rules.ShoveyBallForColor(4) ~= 44 or rules.ShoveyBallForColor(5) ~= 45 or rules.ShoveyBallForColor(6) ~= 46 then return 83 end

  local game = Floor()
  game.objects[14] = 44
  game.ground[15] = 47
  if rules.ShoveyRemaining(game) ~= 1 or not rules.ShoveyMove(game, 2) or rules.ShoveyRemaining(game) ~= 0 or game.objects[15] ~= 0 then return 84 end

  game = Floor()
  game.objects[14] = 45
  game.ground[15] = 51
  if not rules.ShoveyMove(game, 2) or game.ground[15] ~= 0 or game.objects[15] ~= 45 then return 85 end
  game.ground[16] = 48
  if not rules.ShoveyMove(game, 2) or rules.ShoveyRemaining(game) ~= 0 or game.objects[16] ~= 0 then return 86 end

  -- Each colour block goal takes only its own colour, judged after the push
  -- that brings the block there changes its colour.
  game = Floor()
  game.objects[14] = 36
  game.ground[15] = rules.SHOVEY_BLUE_GOAL
  if rules.ShoveyRemaining(game) ~= 1 or not rules.ShoveyMove(game, 2) or game.objects[15] ~= 37 or rules.ShoveyRemaining(game) ~= 0 then return 183 end
  game = Floor()
  game.objects[14] = 37
  game.ground[15] = rules.SHOVEY_BLUE_GOAL
  if not rules.ShoveyMove(game, 2) or game.objects[15] ~= 38 or rules.ShoveyRemaining(game) ~= 1 then return 184 end
  game = Floor()
  game.objects[14] = 55
  game.ground[15] = rules.SHOVEY_BLUE_GOAL + 2
  if not rules.ShoveyMove(game, 2) or game.objects[15] ~= 53 or rules.ShoveyRemaining(game) ~= 0 then return 185 end
  if not rules.ShoveyCellKind(rules.SHOVEY_GREEN_GOAL) or rules.ShoveyCellKind(rules.SHOVEY_STUMP) or rules.ShoveyButtonColor(rules.SHOVEY_BLUE_GOAL) >= 0 then return 186 end

  -- A crate pushed into water floats and carries Shovey; a boat ends the
  -- level like the house.
  game = Floor()
  game.objects[14] = 9
  game.ground[15] = 64
  if not rules.ShoveyMove(game, 2) or game.ground[15] ~= rules.SHOVEY_FLOATING_CRATE or game.objects[15] ~= 0 then return 187 end
  if not rules.ShoveyMove(game, 2) or game.player ~= 15 then return 188 end
  game = Floor()
  game.ground[14] = rules.SHOVEY_BOAT
  if not rules.ShoveyMove(game, 2) or not game.won then return 189 end

  game = Floor()
  game.objects[14] = 46
  game.ground[15] = 47
  if rules.ShoveyMove(game, 2) or game.objects[14] ~= 46 then return 87 end
end

-- A cherry is a second fruit: stepping on it eats it, and it counts to finish.
local function CherryChecks()
  local game = Floor()
  game.ground[14] = 56
  game.ground[50] = 21
  if rules.ShoveyRemaining(game) ~= 2 then return 90 end
  if not rules.ShoveyMove(game, 2) or game.ground[14] ~= 0 or rules.ShoveyRemaining(game) ~= 1 then return 91 end
end

-- A mirror is pushable, a fixed emitter and receiver are solid, and only the
-- matching diagonal delivers this rightward beam to the receiver above it.
local function LaserChecks()
  local game = Floor()
  game.ground[24] = rules.SHOVEY_LASER_RIGHT
  game.ground[14] = rules.SHOVEY_LASER_RECEIVER
  game.objects[27] = rules.SHOVEY_MIRROR_NE
  game.player = 28
  if rules.ShoveyRemaining(game) ~= 1 or rules.ShoveyCanEnter(game, 24, 10) or rules.ShoveyCanEnter(game, 14, 10) then return 190 end
  if not rules.ShoveyMove(game, 0) or game.objects[26] ~= rules.SHOVEY_MIRROR_NE or rules.ShoveyRemaining(game) ~= 0 then return 191 end
  game = Floor()
  game.ground[24] = rules.SHOVEY_LASER_RIGHT
  game.ground[14] = rules.SHOVEY_LASER_RECEIVER
  game.objects[27] = rules.SHOVEY_MIRROR_NW
  game.player = 28
  if rules.ShoveyRemaining(game) ~= 1 or not rules.ShoveyMove(game, 0) or game.objects[26] ~= rules.SHOVEY_MIRROR_NW or rules.ShoveyRemaining(game) ~= 1 then return 192 end
end

-- The abyss ends the game for Shovey, rejects every object and stays open;
-- arrows only admit one way, cracked floor falls once left, ice carries Shovey,
-- a bomb crate breaks a cracked wall, and portals pair by colour.
local function TileChecks()
  local game = Floor()
  game.ground[15] = rules.SHOVEY_PIT
  if not rules.ShoveyMove(game, 2) or not rules.ShoveyMove(game, 2) or not game.lost then return 100 end

  for object = 1, rules.SHOVEY_LAST_KIND do
    if rules.ShoveyMovable(object) and object ~= 40 then
      for direction = 0, 3 do
        game = Floor()
        local start = rules.ShoveyNeighbor(78, (direction + 2) % 4)
        local abyss = rules.ShoveyNeighbor(78, direction)
        game.player = start
        game.direction = direction
        game.ground[abyss] = rules.SHOVEY_PIT
        game.tiles[abyss] = rules.SHOVEY_PIT
        game.objects[78] = object
        -- Both ordinary play and the editor's animated movement must
        -- leave the piece, player, abyss and underlying tile intact.
        local frames = {}
        if rules.ShoveyCanEnter(game, abyss, object) or rules.ShoveyPush(game, 78, direction) or
          rules.ShoveyMove(game, direction) or rules.ShoveyMoveFrames(game, direction, frames) ~= 0 then return 101 end
        if game.player ~= start or game.moves ~= 0 or game.lost or game.objects[78] ~= object or
          game.objects[abyss] ~= 0 or game.ground[abyss] ~= rules.SHOVEY_PIT or game.tiles[abyss] ~= rules.SHOVEY_PIT then return 180 end
      end
    end
  end

  game = Floor()
  game.ground[14] = 68
  if not rules.ShoveyMove(game, 2) then return 102 end
  game = Floor()
  game.ground[15] = 68
  if not rules.ShoveyMove(game, 2) or not rules.ShoveyMove(game, 2) or game.player ~= 15 then return 103 end
  game = Floor()
  game.ground[15] = 66
  rules.ShoveyMove(game, 2)
  rules.ShoveyMove(game, 2)
  if game.player ~= 14 then return 104 end

  game = Floor()
  game.ground[15] = rules.SHOVEY_CRACKED_FLOOR
  if not rules.ShoveyMove(game, 2) or not rules.ShoveyMove(game, 2) or game.ground[15] ~= rules.SHOVEY_CRACKED_FLOOR then return 105 end
  if not rules.ShoveyMove(game, 2) or game.ground[15] ~= rules.SHOVEY_PIT or game.lost then return 110 end

  game = Floor()
  game.ground[14] = rules.SHOVEY_ICE
  game.ground[15] = rules.SHOVEY_ICE
  game.ground[16] = rules.SHOVEY_ICE
  if not rules.ShoveyMove(game, 2) or game.player ~= 17 then return 106 end

  game = Floor()
  game.objects[14] = rules.SHOVEY_BOMB
  game.ground[15] = rules.SHOVEY_CRACKED_WALL
  if not rules.ShoveyMove(game, 2) or game.ground[15] ~= 0 or game.objects[14] ~= 0 or game.objects[15] ~= 0 then return 107 end
  game = Floor()
  game.objects[14] = 9
  game.ground[15] = rules.SHOVEY_CRACKED_WALL
  if rules.ShoveyMove(game, 2) then return 108 end

  game = Floor()
  game.ground[14] = 73
  game.ground[30] = 74
  game.ground[48] = 73
  if not rules.ShoveyMove(game, 2) or game.player ~= 48 then return 109 end
end

local function NatureChecks()
  for color = 0, 4 do
    local moss = Floor()
    local wall = (color == 0) and 14 or rules.SHOVEY_MOSS_WALL + color - 1
    local button = (color == 0) and 13 or rules.SHOVEY_MOSS_BUTTON + color - 1
    moss.ground[14] = wall
    moss.ground[26] = button
    moss.ground[27] = (color == 4) and 13 or rules.SHOVEY_MOSS_BUTTON + color
    moss.objects[27] = 9
    if rules.ShoveyGateColor(wall) >= 0 or rules.ShoveyGateColor(button) >= 0 then return 177 end
    if rules.ShoveyMove(moss, 2) or rules.ShoveyDoorOpen(moss, 14) then return 178 end
    moss.objects[26] = 9
    if not rules.ShoveyDoorOpen(moss, 14) or not rules.ShoveyMove(moss, 2) or moss.player ~= 14 then return 179 end
    local restored_moss = {}
    if not engine.ShoveyRestore(campaign, restored_moss, engine.ShoveySave(campaign, moss)) or not rules.ShoveyDoorOpen(restored_moss, 14) then return 180 end
    moss.objects[26] = 0
    if rules.ShoveyDoorOpen(moss, 14) then return 181 end
    moss.objects[14] = 9
    if not rules.ShoveyDoorOpen(moss, 14) then return 182 end
  end
  -- Matching normal and initially-open gates always move in opposite
  -- directions. Other colours stay untouched, including after save/restore.
  for color = 0, 3 do
    local paired = Floor()
    local normal = (color == 0) and rules.SHOVEY_GATE or 107 + (color - 1) * 3
    local lever = (color == 0) and rules.SHOVEY_LEVER or 108 + (color - 1) * 3
    paired.ground[14] = lever
    paired.ground[26] = normal
    paired.ground[27] = rules.SHOVEY_OPEN_GATE + color
    paired.ground[28] = rules.SHOVEY_OPEN_GATE + (color + 1) % 4
    if rules.ShoveyCanEnter(paired, 26, 10) or not rules.ShoveyCanEnter(paired, 27, 9) then return 160 end
    if not rules.ShoveyMove(paired, 2) or not rules.ShoveyCanEnter(paired, 26, 9) or rules.ShoveyCanEnter(paired, 27, 10) then return 161 end
    if not rules.ShoveyGateOpen(paired, 28) then return 162 end
    local restored_pair = {}
    if not engine.ShoveyRestore(campaign, restored_pair, engine.ShoveySave(campaign, paired)) or rules.ShoveyGateOpen(restored_pair, 27) then return 163 end
    if not rules.ShoveyMove(paired, 2) or rules.ShoveyGateOpen(paired, 26) or not rules.ShoveyGateOpen(paired, 27) then return 164 end
    -- A closing gate waits for its occupant to leave.
    paired.ground[14] = lever + 1
    paired.objects[27] = 9
    if not rules.ShoveyGateOpen(paired, 27) then return 165 end
    paired.objects[27] = 0
    if rules.ShoveyGateOpen(paired, 27) then return 166 end
    -- Any matching lever toggles the circuit, including the second and
    -- third lever. A different colour must remain independent.
    local shared = Floor()
    shared.ground[14] = lever
    shared.ground[25] = lever
    shared.ground[37] = lever
    local other_lever = (color == 3) and rules.SHOVEY_LEVER or 108 + color * 3
    shared.ground[38] = other_lever
    shared.ground[26] = normal
    shared.ground[27] = rules.SHOVEY_OPEN_GATE + color
    if not rules.ShoveyMove(shared, 2) then return 167 end
    if shared.ground[14] ~= lever + 1 or shared.ground[25] ~= lever + 1 or shared.ground[37] ~= lever + 1 then return 168 end
    if not rules.ShoveyGateOpen(shared, 26) or rules.ShoveyGateOpen(shared, 27) or shared.ground[38] ~= other_lever then return 169 end
    if not rules.ShoveyMove(shared, 3) then return 170 end -- Push the second lever below Shovey.
    if shared.ground[14] ~= lever or shared.ground[25] ~= lever or shared.ground[37] ~= lever then return 171 end
    if rules.ShoveyGateOpen(shared, 26) or not rules.ShoveyGateOpen(shared, 27) then return 172 end
    shared.player = 49
    if not rules.ShoveyMove(shared, 1) or not rules.ShoveyGateOpen(shared, 26) then return 173 end
    if not engine.ShoveyRestore(campaign, restored_pair, engine.ShoveySave(campaign, shared)) or not rules.ShoveyGateOpen(restored_pair, 26) then return 174 end
    restored_pair.player = 13
    if not rules.ShoveyMove(restored_pair, 3) or rules.ShoveyGateOpen(restored_pair, 26) or not rules.ShoveyGateOpen(restored_pair, 27) then return 175 end
    -- Older saves can have unsynchronised handles. Either handle still
    -- closes that active circuit instead of leaving the other one on.
    shared.ground[14] = lever + 1
    shared.ground[25] = lever
    shared.ground[37] = lever
    shared.player = 13
    if not rules.ShoveyMove(shared, 3) or rules.ShoveyLeversActive(shared, color) then return 176 end
  end
  local door = Floor()
 door.ground[14] = rules.SHOVEY_DOOR
  if rules.ShoveyCanEnter(door, 14, 9) then return 142 end
  local before_door = rules.ShoveyCopy(door)
  if not rules.ShoveyMove(door, 2) or door.player ~= 14 or door.ground[14] ~= rules.SHOVEY_DOOR_OPEN or door.moves ~= 1 or door.keys ~= 0 then return 143 end
  if not rules.ShoveyCanEnter(door, 14, 9) or rules.ShoveyEvent(before_door, door) ~= rules.SHOVEY_EVENT_DOOR then return 144 end
  local saved_door = {}
  if not engine.ShoveyRestore(campaign, saved_door, engine.ShoveySave(campaign, door)) or saved_door.ground[14] ~= rules.SHOVEY_DOOR_OPEN then return 145 end
  for color = 0, 2 do
    local colored = Floor()
    colored.ground[14] = 108 + color * 3
    for group = 0, 2 do colored.ground[26 + group] = 107 + group * 3 end
    colored.ground[29] = rules.SHOVEY_GATE
    if not rules.ShoveyMove(colored, 2) or colored.player ~= 13 then return 148 end
    for group = 0, 2 do
      if rules.ShoveyGateOpen(colored, 26 + group) ~= (group == color) then return 149 end
    end
    if rules.ShoveyGateOpen(colored, 29) then return 150 end
    if not engine.ShoveyRestore(campaign, saved_door, engine.ShoveySave(campaign, colored)) or not rules.ShoveyGateOpen(saved_door, 26 + color) then return 151 end
    if not rules.ShoveyMove(colored, 2) or rules.ShoveyGateOpen(colored, 26 + color) then return 152 end
    colored = Floor()
    colored.ground[14] = 116 + color * 2
    if not rules.ShoveyMove(colored, 2) or colored.player ~= 14 or colored.ground[14] ~= 117 + color * 2 then return 153 end
  end
  local gate = Floor()
  gate.ground[14] = rules.SHOVEY_LEVER
  gate.ground[26] = rules.SHOVEY_GATE
  if rules.ShoveyCanEnter(gate, 26, 10) then return 135 end
  if not rules.ShoveyMove(gate, 2) or gate.player ~= 13 or gate.ground[14] ~= rules.SHOVEY_LEVER_ON or not rules.ShoveyCanEnter(gate, 26, 10) then return 136 end
  local restored_gate = {}
  if not engine.ShoveyRestore(campaign, restored_gate, engine.ShoveySave(campaign, gate)) or not rules.ShoveyGateOpen(restored_gate, 26) then return 137 end
  if not rules.ShoveyMove(gate, 2) or gate.player ~= 13 or rules.ShoveyCanEnter(gate, 26, 10) then return 138 end
  gate.powers = rules.SHOVEY_SLIDE
  if not rules.ShoveyMove(gate, 2) or gate.ground[14] ~= rules.SHOVEY_LEVER_ON or gate.player ~= 13 then return 139 end
  local animals = { rules.SHOVEY_CHICKEN, rules.SHOVEY_TURTLE, rules.SHOVEY_CRAB }
  local pieces = { 1, 2, 3, 9, 19, 28, 36, 53, rules.SHOVEY_BOMB, 44 }
  for _, animal in ipairs(animals) do
    for direction = 0, 3 do
      local walking = Floor()
      walking.ground[78] = animal
      walking.light_from[78] = direction
      for side = 0, 3 do if side ~= direction then walking.ground[rules.ShoveyNeighbor(78, side)] = 12 end end
      local destination = rules.ShoveyNeighbor(78, direction)
      if not rules.ShoveyAnimalsTick(walking) or walking.ground[destination] ~= animal or walking.light_from[destination] ~= direction then return 140 end
      -- Turning at an obstacle records the direction actually walked.
      walking = Floor()
      walking.ground[78] = animal
      walking.light_from[78] = direction
      walking.ground[destination] = 12
      local turn = (direction + 1) % 4
      for side = 0, 3 do if side ~= turn then walking.ground[rules.ShoveyNeighbor(78, side)] = 12 end end
      destination = rules.ShoveyNeighbor(78, turn)
      if not rules.ShoveyAnimalsTick(walking) or walking.ground[destination] ~= animal or walking.light_from[destination] ~= turn then return 141 end
    end
    local blocked = Floor()
    blocked.ground[14] = animal
    if rules.ShoveyMove(blocked, 2) or blocked.player ~= 13 or blocked.moves ~= 0 then return 126 end
    for _, piece in ipairs(pieces) do
      blocked = Floor()
      blocked.objects[14] = piece
      blocked.ground[15] = animal
      if rules.ShoveyMove(blocked, 2) or blocked.player ~= 13 or blocked.objects[14] ~= piece or blocked.objects[15] ~= 0 or blocked.ground[15] ~= animal then return 127 end
      -- Once the animal walks away, the same push succeeds.
      if not rules.ShoveyTick(blocked) or blocked.ground[15] ~= 0 or not rules.ShoveyMove(blocked, 2) or blocked.objects[15] == 0 then return 128 end
    end
    blocked = Floor()
    blocked.ground[14] = animal
    blocked.player = 13
    blocked.objects[2] = 9
    blocked.ground[15] = rules.SHOVEY_TURTLE
    blocked.ground[26] = rules.SHOVEY_TREE
    if rules.ShoveyAnimalsTick(blocked) and blocked.ground[14] ~= animal then return 129 end
    if blocked.player ~= 13 or blocked.objects[2] ~= 9 or blocked.ground[26] ~= rules.SHOVEY_TREE then return 130 end
  end
  -- The first move is not shared by every animal, and is not always up.
  local wanderers = { rules.SHOVEY_CHICKEN, rules.SHOVEY_TURTLE, rules.SHOVEY_CRAB, 89, 90, 91 }
  for _, animal in ipairs(wanderers) do
    local directions = 0
    for position = 50, 110 do
      if position % rules.SHOVEY_WIDTH >= 2 and position % rules.SHOVEY_WIDTH <= 9 then
        local wandering = Floor()
        if rules.ShoveyFish(animal) then
          for at = 0, rules.SHOVEY_CELLS - 1 do wandering.ground[at] = 64; wandering.tiles[at] = 64 end
        end
        wandering.ground[position] = animal
        wandering.light_from[position] = 4
        if not rules.ShoveyAnimalsTick(wandering) then return 161 end
        local steps = 0
        for direction = 0, 3 do
          local to = rules.ShoveyNeighbor(position, direction)
          if wandering.ground[to] == animal then
            if wandering.light_from[to] ~= direction then return 162 end
            directions = bit.bor(directions, bit.lshift(1, direction))
            steps = steps + 1
          end
        end
        if steps ~= 1 then return 163 end
      end
    end
    assert(not (directions ~= 15), "Classic check 164")
  end
  for fish = 89, 91 do
    local pool = Floor()
    pool.ground[26] = fish
    pool.tiles[26] = 64
    pool.ground[27] = 64
    pool.tiles[27] = 64
    pool.light_from[26] = 2
    if not rules.ShoveyTick(pool) or pool.ground[26] ~= 64 or pool.ground[27] ~= fish or pool.light_from[27] ~= 2 then return 131 end
    if rules.ShoveyCanEnter(pool, 27, 9) then return 132 end
    if not rules.ShoveyTick(pool) or pool.ground[26] ~= fish or pool.ground[27] ~= 64 or pool.light_from[26] ~= 0 then return 146 end
    pool.objects[27] = 9
    if rules.ShoveyTick(pool) or pool.ground[26] ~= fish or pool.objects[27] ~= 9 then return 147 end
  end
  local portals = { 73, 74, 75, 85, 86, 87 }
  for _, portal in ipairs(portals) do
    local paired = Floor()
    paired.ground[14] = portal
    paired.ground[30] = portal
    paired.ground[48] = (portal == 73) and 74 or 73
    if not rules.ShoveyMove(paired, 2) or paired.player ~= 30 or paired.teleports ~= 1 then return 133 end
    paired = Floor()
    paired.objects[14] = 9
    paired.ground[15] = portal
    if rules.ShoveyMove(paired, 2) or paired.objects[14] ~= 9 then return 134 end
  end
  local game = Floor()
  game.ground[14] = rules.SHOVEY_TREE
  game.decorations[14] = rules.SHOVEY_TREE
  if rules.ShoveyMove(game, 2) or game.player ~= 13 then return 120 end
  game = Floor()
  game.objects[14] = 9
  game.ground[15] = rules.SHOVEY_TREE
  if rules.ShoveyMove(game, 2) or game.objects[14] ~= 9 then return 121 end
  game = Floor()
  game.ground[26] = rules.SHOVEY_DOG
  game.light_from[26] = 2
  game.ground[27] = rules.SHOVEY_TREE
  game.objects[38] = 9
  game.player = 25
  if not rules.ShoveyAnimalsTick(game) or game.ground[14] ~= rules.SHOVEY_DOG or game.ground[26] ~= 0 then return 122 end
  if game.ground[27] ~= rules.SHOVEY_TREE or game.objects[38] ~= 9 or game.player ~= 25 then return 123 end
  -- The animal's exact position and facing survive an ordinary game save.
  local saved = engine.ShoveySave(campaign, game)
  local restored = {}
  if not engine.ShoveyRestore(campaign, restored, saved) or restored.ground[14] ~= rules.SHOVEY_DOG or restored.light_from[14] ~= 1 then return 124 end
  if restored.decorations[27] ~= game.decorations[27] then return 125 end
  -- Saving and resuming preserves future wandering, too.
  for step = 0, 19 do
    if rules.ShoveyAnimalsTick(restored) ~= rules.ShoveyAnimalsTick(game) then return 165 end
    for at = 0, rules.SHOVEY_CELLS - 1 do
      if restored.ground[at] ~= game.ground[at] or restored.light_from[at] ~= game.light_from[at] then return 166 end
    end
  end
end

for _, suite in ipairs({ OrientationChecks, TickChecks, EventChecks, ColorChecks, CherryChecks,
  LaserChecks, TileChecks, NatureChecks }) do
  local result = suite()
  assert(not result, "Classic check " .. tostring(result))
end
for level = 1, campaign.count do
  local game, loaded = {}, {}
  assert(engine.ShoveyLoad(campaign, game, level) and game.player >= 0, "load level " .. level)
  local saved = engine.ShoveySave(campaign, game)
  assert(engine.ShoveyRestore(campaign, loaded, saved) and engine.ShoveySave(campaign, loaded) == saved,
    "round-trip level " .. level)
end
-- Changes before the first save must not modify the comparison board.
do
  local board, restored = {}, {}
  assert(engine.ShoveyLoad(campaign, board, 1))
  board.tiles[0] = board.tiles[0] == 0 and 12 or 0
  board.decorations[0] = rules.SHOVEY_BARREL
  local checkpoint = engine.ShoveySave(campaign, board)
  assert(string.sub(checkpoint, 1, 2) == "P3")
  assert(engine.ShoveyRestore(campaign, restored, checkpoint))
  assert(restored.tiles[0] == board.tiles[0] and restored.decorations[0] == board.decorations[0])
  local replacement = { boards = { campaign.boards[2] }, count = campaign.count }
  assert(engine.ShoveyLoad(replacement, board, 1))
  assert(string.sub(engine.ShoveySave(replacement, board), 1, 2) == "P1")
  assert(string.sub(engine.ShoveySave(campaign, board), 1, 2) ~= "P1")
end
assert(not engine.ShoveyLoad(campaign, {}, campaign.count + 1), "no board after the last level")
print("Classic mechanics, orientation and board save round-trips passed")

local progress = require("../game/profile/progress")
local earned, game = progress.ShoveyProgressNew(), {}
local function unlocked(level) return progress.ShoveyLevelUnlocked(campaign, earned, level) end
assert(unlocked(1) and not unlocked(2) and not unlocked(0), "only the first puzzle starts unlocked")
assert(engine.ShoveyLoad(campaign, game, 1))
progress.ShoveyRecordWin(campaign, earned, game)
assert(not earned.completed[1] and earned.unlocked == 1, "opening a level is not a win")
game.won = true
progress.ShoveyRecordWin(campaign, earned, game)
assert(earned.completed[1] and earned.unlocked == 1 and unlocked(2) and not unlocked(3), "winning unlocks the next level")
assert(engine.ShoveyLoad(campaign, game, 2) and not game.won)
game.moves = 5
local saved = progress.ShoveyCampaignSave(campaign, earned, game)
local restored, position = progress.ShoveyCampaignRestore(campaign, saved)
assert(restored and restored.unlocked == 1 and restored.completed[1] and position.level == 2 and position.moves == 5,
  "campaign restore preserves the active position and completion")
-- C1 omitted the fingerprint and C2 adds it after the same 175 completion flags.
local mismatchedMark = "00000000"
local boardText = string.sub(saved, 1007, 2478)
if string.sub(boardText, 1, 2) ~= "P1" then boardText = "P1" .. string.sub(boardText, 3) end
local marks = string.sub(saved, 7, 181)
restored, position = progress.ShoveyCampaignRestore(campaign, "C102" .. marks .. boardText)
assert(restored and restored.unlocked == 2 and restored.completed[1] and position.level == 2 and position.moves == 0,
  "C1 restore preserves old progress and starts its level over")
restored, position = progress.ShoveyCampaignRestore(campaign, "C202" .. marks .. boardText .. mismatchedMark)
assert(restored and position.level == 2 and position.moves == 0, "a changed C2 board restarts its level")
local function readValid(name) if name == "local.campaign" then return saved end end
local function readInvalid(name) if name == "local.campaign" then return "corrupted" end end
local _, _, playedLevel = progress.load(campaign, readValid)
assert(playedLevel == 2, "a previous device position keeps its selection")
local _, startup, invalidSelection = progress.load(campaign, readInvalid)
assert(startup.level == 1 and not invalidSelection, "a corrupt position is not an explicit device selection")
print("Classic current and legacy campaign restores passed")

-- Use the same opening path as the title. The filesystem is the only host
-- capability exercised when a level changes.
local records = {}
love = { filesystem = { write = function(name, text) records[name] = text; return true end } }
local view = require("../game/player")
local title = require("../game/ui/title")
view.campaign, view.progress, view.rewards = campaign, progress.ShoveyProgressNew(), {}
view.game = {}
assert(engine.ShoveyLoad(campaign, view.game, 1))
title.activate(view)
assert(view.page == "play" and view.game.level == 1)
view.game.won = true
view.page = "title"
title.activate(view)
assert(view.game.level == 2 and not view.game.won and view.progress.unlocked == 1 and view.progress.completed[1],
  "opening after a win starts the next level")
view:play(1, true)
assert(view.game.level == 1, "the earned level can be replayed")
view.page, view.game.lost = "title", true
title.activate(view)
assert(view.game.level == 1 and view.game.lost, "opening keeps a selected lost replay")
view.page, view.playedLevel = "title", nil
title.activate(view)
assert(view.game.level == 2 and view.game.moves == 0, "opening without an explicit replay starts the newest puzzle")
view.page, view.game.moves = "title", 7
title.activate(view)
assert(view.game.level == 2 and view.game.moves == 7, "opening keeps an unfinished puzzle")
view.page, view.playedLevel, view.game.lost = "title", nil, true
title.activate(view)
assert(view.game.level == 2 and not view.game.lost and view.game.moves == 0, "opening restarts a lost puzzle")
view:play(3, true)
assert(view.game.level == 2, "selecting a locked puzzle preserves the board")
assert(records["local.campaign"], "the selected board is recorded")
print("Classic title opening, unfinished replay, restart and locked selection passed")

-- A browser stores a win over several frames. A quick Next must not drop it.
do
  local play, stored = require("../game/play/shovey_view"), 0
  view.earnedWin = function(self) stored = stored + 1; assert(self.game.level == 1 and self.game.won); return true end
  for stage = 1, 3 do
    view:play(1, true)
    local before = stored
    view.game.won = true
    view.completionPath = { level = 1, submitted = true, host = {}, start = function(self, game) self.level = game.level end,
      save = function() return true end, keepBest = function() return true end }
    view.saveDue, view.checkpointPending = true, true
    for _ = 2, stage do play.saveStep(view, true) end
    assert(stored == before and view.checkpointPending, "the win is stored in its last part")
    view:play(2)
    assert(view.game.level == 2 and stored == before + 1, "Next dropped a win after part " .. stage)
  end
  print("Next stores a win that is still being saved")
end

-- The UI module registers a LÖVE loop. These assertions use the player
-- callbacks directly and do not start a second, interactive game afterward.
os.exit(0)
