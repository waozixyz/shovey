local rules = require("../puzzle/rules")
local guide = {}
local keys = { [0] = "shovey_friend_welcome", "shovey_tip_ball", "shovey_friend_crates", "shovey_friend_fruit",
  "shovey_friend_stars", "shovey_tip_lever", "shovey_friend_buttons", "shovey_friend_paint", "shovey_friend_portals",
  "shovey_friend_trail", "shovey_friend_reverse", "shovey_friend_shots", "shovey_friend_charge", "shovey_friend_wagon",
  "shovey_friend_keys", "shovey_friend_ice", "shovey_friend_color_blocks", "shovey_friend_shadow", "shovey_friend_animals",
  "shovey_friend_bridge", "shovey_friend_boat", "shovey_friend_cracks", "shovey_friend_bomb", "shovey_friend_arrows",
  "shovey_friend_slide", "shovey_friend_sensors", "shovey_tip_colors", "shovey_tip_restart", "shovey_friend_doors",
  "shovey_friend_abyss", "shovey_tip_lasers", "shovey_tip_bees", "shovey_tip_shooters" }
local firstPictures = { [0] = 10, 1, 9, 21, 19, rules.SHOVEY_LEVER, rules.SHOVEY_MOSS_BUTTON,
  15, 8, 11, 25, 26, 27, 29, 33, rules.SHOVEY_ICE, 36, 40, 82, 9, rules.SHOVEY_BOAT,
  rules.SHOVEY_CRACKED_FLOOR, rules.SHOVEY_BOMB, 66, 35, 20, 1, 10, rules.SHOVEY_DOOR,
  65, rules.SHOVEY_MIRROR_NE, rules.SHOVEY_HIVE, rules.SHOVEY_SHOOTER_LEFT }
local secondPictures = { [0] = 7, 4, 18, 7, 19, rules.SHOVEY_GATE, rules.SHOVEY_MOSS_WALL,
  1, 8, 10, 10, 28, 10, 32, 34, 10, 39, 10, 10, 64, 10, 10, rules.SHOVEY_CRACKED_WALL,
  10, 10, 22, 4, 7, rules.SHOVEY_DOOR_OPEN, 10, rules.SHOVEY_LASER_RECEIVER, rules.SHOVEY_BEES, 9 }
local kinds = {
  [9] = 2, [18] = 2, [21] = 3, [56] = 3, [19] = 4, [8] = 8, [11] = 9, [25] = 10,
  [26] = 11, [28] = 11, [27] = 12, [29] = 13, [30] = 13, [31] = 13, [32] = 13,
  [33] = 14, [34] = 14, [40] = 17, [35] = 24, [20] = 25, [22] = 25, [23] = 25,
  [24] = 25, [41] = 25, [42] = 25,
}
kinds[rules.SHOVEY_ICE] = 15
kinds[rules.SHOVEY_BOAT] = 20
kinds[rules.SHOVEY_CRACKED_FLOOR] = 21
kinds[rules.SHOVEY_BOMB] = 22
kinds[rules.SHOVEY_LASER_RECEIVER] = 30
kinds[rules.SHOVEY_BEES], kinds[rules.SHOVEY_HIVE] = 31, 31

function guide.pictures(topic)
  return firstPictures[topic], secondPictures[topic]
end

local function classify(kind)
  if rules.ShoveyBallColor(kind) > 0 or rules.ShoveyPitColor(kind) > 0 then
    return 1
  elseif rules.ShoveyShooter(kind) then
    return 32
  elseif rules.ShoveyLever(kind) or rules.ShoveyGateColor(kind) >= 0 then
    return 5
  elseif rules.ShoveyButtonColor(kind) >= 0 or rules.ShoveyMossColor(kind) >= 0 then
    return 6
  elseif rules.ShoveyPaintColor(kind) > 0 then
    return 7
  elseif rules.ShoveyColorPortal(kind) then
    return 8
  elseif rules.ShoveyColorBlock(kind) or rules.ShoveyColorGoal(kind) then
    return 16
  elseif rules.ShoveyAnimal(kind) and not rules.ShoveyFish(kind) then
    return 18
  elseif rules.ShoveyArrow(kind) >= 0 then
    return 23
  elseif rules.ShoveyClosedDoor(kind) or rules.ShoveyOpenDoor(kind) then
    return 28
  elseif rules.ShoveyDrop(kind) then
    return 29
  elseif rules.ShoveyMirror(kind) or rules.ShoveyLaserEmitter(kind) then
    return 30
  end
end

-- A piece has the same lesson on every board. Most cells contain floor
-- or empty space, so remember those negative classifications too.
function guide.kind(kind)
  local topic = kinds[kind]
  if topic == nil then
    topic = classify(kind) or false
    kinds[kind] = topic
  end
  return topic or nil
end

function guide.steps(from, to)
  local width = rules.SHOVEY_WIDTH
  return math.abs(from % width - to % width) + math.abs(math.floor(from / width) - math.floor(to / width))
end

-- Match the board cliffs, including holes left by collapsed floors. Lava shares
-- the lesson but has its own edges and must not join an abyss.
function guide.abyss(game, at)
  return at >= 0 and (game.tiles[at] == rules.SHOVEY_PIT or game.ground[at] == rules.SHOVEY_PIT)
end

function guide.focus(game, topic)
  local nearest, best = -1, math.huge
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local ground, object = game.ground[at], game.objects[at]
    if topic == 2 then
      if ground == 18 and object == 0 then
        return at
      end
    elseif (topic == 0 and rules.ShoveyHome(ground)) or (topic == 29 and guide.abyss(game, at)) or
        guide.kind(ground) == topic or guide.kind(object) == topic then
      if topic ~= 28 then
        return at
      end
      local distance = guide.steps(game.player, at)
      if distance < best then
        nearest, best = at, distance
      end
    end
  end
  return nearest
end

-- Lessons depend on which pieces are present, not their positions. Keep
-- floors and objects separate for goals, bridges and ball colors.
local function lessons(floors, objects, pit)
  local topics = { [0] = true, [29] = pit or nil }
  for floor in pairs(floors) do
    local topic = guide.kind(floor)
    if topic then topics[topic] = true end
  end
  local colors, colorCount = {}, 0
  for object in pairs(objects) do
    local topic = guide.kind(object)
    if topic then topics[topic] = true end
    local color = rules.ShoveyBallColor(object)
    if color > 0 and not colors[color] then
      colors[color], colorCount = true, colorCount + 1
    end
  end
  topics[2] = topics[2] and floors[18] == true
  topics[19] = objects[9] == true and floors[64] == true
  topics[26] = colorCount > 1
  return topics
end

function guide.topics(game)
  local floors, objects, pit = {}, {}, false
  local ground, pieces, tiles = game.ground, game.objects, game.tiles
  for at = 0, rules.SHOVEY_CELLS - 1 do
    floors[ground[at]], objects[pieces[at]] = true, true
    pit = pit or tiles[at] == rules.SHOVEY_PIT
  end
  return lessons(floors, objects, pit)
end

-- The lessons of a level that is not open.
function guide.levelTopics(data) return lessons(rules.ShoveyLevelKinds(data)) end

-- Whether a level stores the piece KIND, as two of its hex digits.
local function stores(data, kind)
  local digits, at = string.format("%02x", kind), 0
  repeat at = string.find(data, digits, at + 1, true) until not at or at % 2 == 1
  return at ~= nil
end

local function storesAny(data, pieces)
  for _, kind in ipairs(pieces) do
    if stores(data, kind) then return true end
  end
  return false
end

-- The pieces that can bring each lesson.
local pieces
local function piecesOf(topic)
  if not pieces then
    pieces = { [29] = {} }
    for kind = 1, 255 do
      local lesson = guide.kind(kind)
      if lesson then
        pieces[lesson] = pieces[lesson] or {}
        table.insert(pieces[lesson], kind)
      end
    end
    table.insert(pieces[29], rules.SHOVEY_PIT)
    -- A cracked floor on a wall is a cracked wall.
    local wall = guide.kind(rules.SHOVEY_CRACKED_WALL)
    if wall then table.insert(pieces[wall], rules.SHOVEY_CRACKED_FLOOR) end
  end
  return pieces[topic] or {}
end

local function storesColors(data)
  local first
  for kind = 1, 255 do
    local color = rules.ShoveyBallColor(kind)
    if color > 0 and color ~= first and stores(data, kind) then
      if first then return true end
      first = color
    end
  end
  return false
end

-- Whether a level has the lesson TOPIC. Few levels need their cells read, as
-- most of them do not store its pieces.
function guide.teaches(data, topic)
  if topic == 0 then return true end
  if #data > rules.SHOVEY_CELLS * 2 then
    local possible
    if topic == 26 then possible = storesColors(data)
    elseif topic == 19 then possible = stores(data, 9) and stores(data, 64)
    else possible = storesAny(data, piecesOf(topic)) and (topic ~= 2 or stores(data, 18)) end
    if not possible then return false end
  end
  return guide.levelTopics(data)[topic] == true
end

-- Only a demonstrated mechanic completes its lesson. Walking elsewhere or
-- merely pushing a task piece must not dismiss advice about its goal.
function guide.completed(before, after, changes)
  local done = {}
  if before.level ~= after.level or after.lost then return done end
  if after.won then return guide.topics(before) end
  local old, new, oldBalls, newBalls = {}, {}, 0, 0
  changes = changes or rules.ShoveyChanges(before, after)
  local remote = changes.remote
  for index = 1, #changes + #remote do
    local at = changes[index] or remote[index - #changes]
    local ground, nextGround = before.ground[at], after.ground[at]
    local object, nextObject = before.objects[at], after.objects[at]
    -- Unchanged objects cancel out of the counts. A receiver can still
    -- light up when a piece moves elsewhere along its beam.
    if object ~= nextObject or ground ~= nextGround then
      old[object], new[nextObject] = (old[object] or 0) + 1, (new[nextObject] or 0) + 1
      if rules.ShoveyBallColor(object) > 0 then oldBalls = oldBalls + 1 end
      if rules.ShoveyBallColor(nextObject) > 0 then newBalls = newBalls + 1 end
      if ground == 18 and not rules.ShoveyCrate(object) and rules.ShoveyCrate(nextObject) then done[2] = true end
      if (ground == 21 or ground == 56) and nextGround ~= ground then done[3] = true end
      if rules.ShoveyLever(ground) and ground ~= nextGround then done[5] = true end
      if rules.ShoveyButtonColor(ground) >= 0 and object == 0 and nextObject ~= 0 then done[6] = true end
      if rules.ShoveyPaintColor(ground) > 0 and ground ~= nextGround then done[7] = true end
      if ground == 34 and nextGround ~= ground then done[14] = true end
      if rules.ShoveyColorGoal(ground) and not rules.ShoveyGoalDone(ground, object) and
        rules.ShoveyGoalDone(nextGround, nextObject) then done[16] = true end
      if nextGround == rules.SHOVEY_FLOATING_CRATE and ground ~= nextGround then done[19] = true end
      if ground == rules.SHOVEY_CRACKED_FLOOR and nextGround == rules.SHOVEY_PIT then done[21] = true end
      if ground == rules.SHOVEY_CRACKED_WALL and ground ~= nextGround then done[22] = true end
      if (ground == 20 or ground == 41) and ground ~= nextGround then done[25] = true end
      if rules.ShoveyClosedDoor(ground) and rules.ShoveyOpenDoor(nextGround) then done[28] = true end
    end
    if ground == rules.SHOVEY_LASER_RECEIVER and not rules.ShoveyLaserLit(before, at) and
      rules.ShoveyLaserLit(after, at) then done[30] = true end
  end
  for kind, count in pairs(old) do
    if (new[kind] or 0) < count then
      if kind == 19 then done[4] = true end
      if kind == 28 then done[11] = true end
      if kind == 40 then done[17] = true end
    end
  end
  if newBalls < oldBalls then done[1], done[26] = true, true end
  if after.teleports > before.teleports then done[8] = true end
  local gained = bit.band(after.powers, bit.bnot(before.powers))
  if bit.band(gained, rules.SHOVEY_TRAIL) ~= 0 then done[9] = true end
  if bit.band(gained, rules.SHOVEY_REVERSE) ~= 0 then done[10] = true end
  if bit.band(before.powers, rules.SHOVEY_AMMO) ~= 0 and bit.band(after.powers, rules.SHOVEY_AMMO) == 0 then done[11] = true end
  if bit.band(gained, rules.SHOVEY_CHARGED) ~= 0 then done[12] = true end
  if bit.band(gained, rules.SHOVEY_SLIDE) ~= 0 then done[24] = true end
  if before.player ~= after.player then
    local ground = before.ground[after.player]
    if ground == rules.SHOVEY_ICE then done[15] = true end
    if rules.ShoveyArrow(ground) >= 0 then done[23] = true end
  end
  return done
end

function guide.decode(text)
  if not text or (not string.match(text, "^G1%x+$") and not string.match(text, "^G2%x+$")) or
    (#text ~= 10 and #text ~= 18) then
    return nil
  end
  local seen = {}
  local mask = tonumber(string.sub(text, #text == 10 and -8 or -9), 16)
  for topic = 0, #keys do
    seen[topic] = math.floor(mask / 2 ^ topic) % 2 == 1
  end
  return seen
end

function guide.encode(seen)
  local mask = 0
  for topic = 0, #keys do
    if seen[topic] then
      mask = mask + 2 ^ topic
    end
  end
  local hi = math.floor(mask / 4294967296)
  local lo = string.format("%08x", mask % 4294967296)
  return hi > 0 and "G20000000" .. hi .. lo or "G1" .. lo
end

guide.keys = keys
return guide
