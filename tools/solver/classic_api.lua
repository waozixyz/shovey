-- C search boundary over the same rules, deadlock checks and estimates as
-- the Lua player. Keep the 725-byte search vector stable across frontends.
local rules = require("../../game/puzzle/rules")
local deadlocks = require("../../game/solver/classic_deadlocks")
local estimate = require("../../game/solver/classic_estimate")
local api = {}
local copy = rules.ShoveyCopy
local restoreVector
function api.useCopy(implementation, restore)
  copy = implementation
  local flags = {}
  for kind = 0, 255 do
    local animal = rules.ShoveyAnimal(kind)
    flags[kind] = (animal and not rules.ShoveyFish(kind) and 2 or 0) +
      ((animal or kind == 29) and 4 or 0)
  end
  restoreVector = restore(flags)
end
function api.useQueries(implementation)
  local leverColor, leverActive, mossColor, buttonColor, shooter = {}, {}, {}, {}, {}
  local decorFloor, lever = {}, {}
  for kind = 0, 255 do
    leverColor[kind], leverActive[kind] = rules.ShoveyLeverColor(kind), rules.ShoveyLeverActive(kind)
    mossColor[kind], buttonColor[kind] = rules.ShoveyMossColor(kind), rules.ShoveyButtonColor(kind)
    shooter[kind] = rules.ShoveyShooter(kind)
    decorFloor[kind], lever[kind] = rules.ShoveyDecorFloor(kind), rules.ShoveyLever(kind)
  end
  local actions = { movable = {}, crate = {}, colorBlock = {}, closedDoor = {}, home = {},
    drop = {}, portal = {}, arrow = {}, ball = {}, pit = {}, paint = {}, ballForColor = {}, colorGoal = {}, goalDone = {},
    gateColor = {}, gateStartsOpen = {},
    toggle = rules.ShoveyToggleLevers, sensor = rules.ShoveySensor, laserLit = rules.ShoveyLaserLit }
  for kind = 0, 255 do
    actions.movable[kind], actions.crate[kind] = rules.ShoveyMovable(kind), rules.ShoveyCrate(kind)
    actions.colorBlock[kind], actions.closedDoor[kind] = rules.ShoveyColorBlock(kind), rules.ShoveyClosedDoor(kind)
    actions.home[kind], actions.drop[kind] = rules.ShoveyHome(kind), rules.ShoveyDrop(kind)
    actions.portal[kind], actions.arrow[kind] = rules.ShoveyColorPortal(kind), rules.ShoveyArrow(kind)
    actions.ball[kind], actions.paint[kind] = rules.ShoveyBallColor(kind), rules.ShoveyPaintColor(kind)
    actions.pit[kind] = rules.ShoveyPitColor(kind)
    actions.gateColor[kind], actions.gateStartsOpen[kind] = rules.ShoveyGateColor(kind), rules.ShoveyGateStartsOpen(kind)
    actions.colorGoal[kind] = rules.ShoveyColorGoal(kind)
    if actions.colorGoal[kind] then
      local done = {}
      for object = 0, 255 do done[object] = rules.ShoveyGoalDone(kind, object) end
      actions.goalDone[kind] = done
    end
  end
  for color = 1, 6 do actions.ballForColor[color] = rules.ShoveyBallForColor(color) end
  local dynamicFloor, floorPermissions = {}, {}
  local probe = { ground = {}, objects = {}, player = -1, powers = 0 }
  for kind = 0, 255 do
    dynamicFloor[kind] = mossColor[kind] >= 0 or rules.ShoveyGateColor(kind) >= 0 or
      kind == rules.SHOVEY_BEES or kind == 26 or rules.ShoveyArrow(kind) >= 0
    if not dynamicFloor[kind] then
      local permissions = {}
      probe.ground[0], probe.objects[0] = kind, 0
      for object = 0, 255 do permissions[object] = rules.ShoveyFloorAllows(probe, 0, object) end
      floorPermissions[kind] = permissions
    end
  end
  local queries = implementation(leverColor, leverActive, mossColor, buttonColor, shooter,
    rules.ShoveyShadowAdvance, rules.ShoveyShootersStep, floorPermissions, dynamicFloor, rules.ShoveyFloorAllows, decorFloor, lever, actions)
  api.nativePlainStep = queries.plainStep
  api.nativeMove = queries.ShoveyMove
  api.nativeQueries = queries
  queries.plainStep = nil
  for name, query in pairs(queries) do rules[name] = query end
  queries.floorPermissions = floorPermissions
  queries.dynamicFloor = dynamicFloor
end
function api.useChecks(implementation) deadlocks.useNative(implementation) end
function api.useDistances(implementation) estimate.useNative(implementation, api.nativeQueries) end
local initial, base, game, map, terrain, focused
local shadow, shooters, doors, walkerDependent, ticking

function api.load(hex, level)
  initial = {}
  if not rules.ShoveyLoadData(initial, level, hex) then return false end
  base, game = copy(initial), copy(initial)
  map, terrain = deadlocks.prepare(initial), estimate.prepare(initial)
  shadow, shooters, doors, walkerDependent, ticking = false, false, terrain.doors, false, false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if initial.objects[at] == 40 then shadow = true end
    if rules.ShoveyShooter(initial.ground[at]) then shooters = true end
    local animal = rules.ShoveyAnimal(initial.ground[at])
    walkerDependent = walkerDependent or (animal and not rules.ShoveyFish(initial.ground[at]))
    ticking = ticking or animal or initial.ground[at] == 29
  end
  focused = nil
  return true
end

function api.encode()
  local bytes = {}
  for _, layer in ipairs({ game.ground, game.objects, game.light_from }) do
    for at = 0, rules.SHOVEY_CELLS - 1 do
      local value = layer[at]
      if value < 0 or value > 255 then return nil end
      bytes[#bytes + 1] = string.char(value)
    end
  end
  local facing = bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 and game.direction or 0
  if game.player < 0 or game.player >= rules.SHOVEY_CELLS or facing < 0 or facing > 3 or
    game.powers < 0 or game.powers > 255 or game.keys < 0 or game.keys > 255 then return nil end
  bytes[#bytes + 1] = string.char(game.player, facing, game.powers, game.keys,
    (game.won and 1 or 0) + (game.lost and 2 or 0))
  return table.concat(bytes)
end

function api.decode(bytes)
  -- The base is never played. Its cosmetic fields and layers stay initial;
  -- decoding replaces every mutable search field below.
  if type(bytes) == "userdata" then
    local flags = restoreVector(base, bytes)
    shadow = bit.band(flags, 1) ~= 0
    walkerDependent = bit.band(flags, 2) ~= 0
    ticking = bit.band(flags, 4) ~= 0
    game = copy(base, game)
    return
  end
  assert(#bytes == 725, "invalid Classic solver state")
  for at = 0, rules.SHOVEY_CELLS - 1 do
    base.ground[at] = string.byte(bytes, at + 1)
    base.objects[at] = string.byte(bytes, at + 241)
    base.light_from[at] = string.byte(bytes, at + 481)
  end
  base.player, base.direction, base.powers, base.keys = string.byte(bytes, 721, 724)
  local flags = string.byte(bytes, 725)
  base.won, base.lost = bit.band(flags, 1) ~= 0, bit.band(flags, 2) ~= 0
  shadow, walkerDependent, ticking = false, false, false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if base.objects[at] == 40 then shadow = true end
    local animal = rules.ShoveyAnimal(base.ground[at])
    walkerDependent = walkerDependent or (animal and not rules.ShoveyFish(base.ground[at]))
    ticking = ticking or animal or base.ground[at] == 29
  end
  game = copy(base, game)
end

function api.reset() game = copy(base, game) end

function api.act(action)
  if action >= 0 and action <= 3 then return rules.ShoveyMove(game, action) end
  if action == 4 then return rules.ShoveyFire(game) end
  if action == 5 then return ticking and rules.ShoveyTick(game) end
  return false
end

function api.won() return game.won end
function api.lost() return game.lost end
function api.remaining() return rules.ShoveyRemaining(game) end
function api.player() return game.player end
function api.state() return game end
function api.baseState() return base end
function api.actorFlags() return (shadow and 1 or 0) + (shooters and 2 or 0) end
function api.ground(at) return game.ground[at] end
function api.neighbor(at, direction) return rules.ShoveyNeighbor(at, direction) end

function api.progress()
  local count = api.remaining()
  if doors then
    for at = 0, rules.SHOVEY_CELLS - 1 do
      if game.ground[at] == 13 and game.objects[at] ~= 0 then return count end
    end
    count = count + 1
  end
  return count
end

function api.walker()
  local facing = bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 and game.direction or 0
  return game.player * 4 + facing
end

function api.setWalker(walker)
  base.player, base.direction = math.floor(walker / 4), walker % 4
end

-- Promise only transitions whose search vector differs in the walker.
-- Floor permission comes from the production rules. Levers and key doors
-- handle a rejected entry before that check, so always run those actions.
function api.plainStep(direction)
  local stepPowers = bit.bor(rules.SHOVEY_TRAIL, rules.SHOVEY_REVERSE, rules.SHOVEY_SLIDE)
  if bit.band(base.powers, stepPowers) ~= 0 then return -1 end
  local to = rules.ShoveyNeighbor(base.player, direction)
  local facing = bit.band(base.powers, rules.SHOVEY_AMMO) ~= 0 and direction or 0
  if to < 0 then return base.player * 4 + facing end
  local ground = base.ground[to]
  if not rules.ShoveyLever(ground) and not (ground == 34 and base.keys > 0) and
    not rules.ShoveyFloorAllows(base, to, 10) then return base.player * 4 + facing end
  local object = base.objects[to]
  if object ~= 0 and object ~= 40 and not rules.ShoveyLever(ground) and
    not (ground == 34 and base.keys > 0) then
    local target = rules.ShoveyNeighbor(to, direction)
    if not rules.ShoveyMovable(object) or target < 0 or base.objects[target] ~= 0 then
      return base.player * 4 + facing
    end
    local kind = base.ground[target]
    local arrow = rules.ShoveyArrow(kind)
    local breaks = (object == rules.SHOVEY_BOMB and kind == rules.SHOVEY_CRACKED_WALL) or
      (rules.ShoveyCrate(object) and kind == 64)
    if not breaks and ((arrow >= 0 and arrow ~= direction) or
      (arrow < 0 and not rules.ShoveyFloorAllows(base, target, object))) then
      return base.player * 4 + facing
    end
  end
  if shadow or shooters or (ground ~= 0 and not rules.ShoveyDecorFloor(ground)) or
    base.objects[to] ~= 0 or base.ground[base.player] == rules.SHOVEY_CRACKED_FLOOR then return -1 end
  return to * 4 + facing
end

function api.actions()
  return 15 + (bit.band(base.powers, rules.SHOVEY_AMMO) ~= 0 and 16 or 0) + (ticking and 32 or 0)
end

function api.wastedThrow()
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if game.objects[at] ~= base.objects[at] or base.ground[at] == 26 then return false end
  end
  return true
end

function api.walkerFree(action)
  return action == 5 and not walkerDependent
end

function api.dead() return deadlocks.blocked(game, map) end
function api.permanentWall(kind) return deadlocks.permanentWall(kind, map.waterMayBridge) end
function api.focus() focused = estimate.focus(game, terrain); return focused end
function api.estimate() return estimate.score(game, terrain) end

function api.actionCost(action)
  if action < 0 or action > 3 or not terrain.spare then return 1 end
  local at = rules.ShoveyNeighbor(game.player, action)
  if at < 0 or not rules.ShoveyCrate(game.objects[at]) or (focused and focused[at]) then return 1 end
  return 16
end

function api.pushKind(action)
  if action < 0 or action > 3 then return 0 end
  local at = rules.ShoveyNeighbor(game.player, action)
  if at < 0 then return 0 end
  local kind = game.objects[at]
  return kind ~= 40 and rules.ShoveyMovable(kind) and kind or 0
end

function api.actionFeatures(action)
  if action < 0 or action > 3 then return 0 end
  local at = rules.ShoveyNeighbor(game.player, action)
  if at < 0 then return 0 end
  local ground, features = game.ground[at], 0
  if rules.ShoveyArrow(ground) >= 0 then features = bit.bor(features, 1) end
  if ground == 8 or rules.ShoveyColorPortal(ground) then features = bit.bor(features, 2) end
  if ground == 11 and bit.band(game.powers, rules.SHOVEY_TRAIL) == 0 then features = bit.bor(features, 4) end
  if rules.ShoveyMossColor(ground) >= 0 or rules.ShoveyGateColor(ground) >= 0 then features = bit.bor(features, 8) end
  if rules.ShoveyLever(ground) then features = bit.bor(features, 16) end
  if ground == 35 or ground == rules.SHOVEY_ICE then features = bit.bor(features, 128) end
  if ground == 25 and bit.band(game.powers, rules.SHOVEY_REVERSE) == 0 then features = bit.bor(features, 512) end
  if api.pushKind(action) ~= 0 then
    local to = rules.ShoveyNeighbor(at, action)
    if to >= 0 then
      if rules.ShoveyPaintColor(game.ground[to]) > 0 then features = bit.bor(features, 32) end
      if rules.ShoveyButtonColor(game.ground[to]) >= 0 then features = bit.bor(features, 64) end
      if rules.ShoveyMirror(game.objects[at]) then features = bit.bor(features, 256) end
    end
  end
  return features
end

return api
