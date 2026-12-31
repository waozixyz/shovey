local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local board = require("../game/play/shovey_board")
local effects = require("../game/play/board_effects")
local json = require("../game/puzzle/json")
local neighbor, move, copy = rules.ShoveyNeighbor, rules.ShoveyMove, rules.ShoveyCopy
local atlas = json.decode(fixture.read("assets/shovey/sprites/atlas.json")).frames

local function selected(state, kind)
  local found
  for _, effect in ipairs(state.list) do
    if effect.kind == kind then
      assert(not found, "one event creates one " .. kind .. " effect")
      found = effect
    end
  end
  return found
end

local function starts()
  local function load(cells)
    cells[0] = 10
    return rules.ShoveyLoadData({}, 1, fixture.hex(cells))
  end
  assert(not load({ [13] = 19, [14] = 19 }), "horizontally adjacent stars are refused")
  assert(not load({ [13] = 19, [25] = 19 }), "vertically adjacent stars are refused")
  assert(load({ [13] = 19, [15] = 19 }), "stars two cells apart load")
  assert(load({ [11] = 19, [12] = 19 }), "stars on opposite row edges do not touch")
end

local function starMerges()
  for direction = 0, 3 do
    local meeting = 100
    local reverse = (direction + 2) % 4
    local mover, partner = neighbor(meeting, reverse), neighbor(meeting, direction)
    local game = fixture.board(neighbor(mover, reverse))
    game.objects[mover], game.objects[partner] = 19, 19
    local initial = copy(game)
    local state = effects.record(nil, initial, game, 10)
    assert(not selected(state, "stars"), "no pulse before the push")
    assert(move(game, direction) and game.objects[meeting] == 0 and game.objects[partner] == 0,
      "the joined stars disappear")
    state = effects.record(state, initial, game, 10.1)
    local merge = assert(selected(state, "stars"), "the join pulses")
    assert(merge.at == meeting and merge.start == 10.1 and #merge.cells == 2 and merge.cells[2] == partner)
    state = effects.record(state, copy(game), game, 10.2)
    assert(selected(state, "stars") == merge, "an unchanged frame keeps the original pulse")
    state = effects.record(nil, initial, initial, 10.3)
    assert(not selected(state, "stars"), "a fresh effects state has no old pulse")

    local extra = neighbor(meeting, (direction + 1) % 4)
    game = copy(initial)
    game.objects[extra] = 19
    local before = copy(game)
    assert(move(game, direction), "the star joins a group")
    merge = assert(selected(effects.record(nil, before, game, 11.1), "stars"))
    local cells = {}
    for _, at in ipairs(merge.cells) do cells[at] = true end
    assert(#merge.cells == 3 and cells[meeting] and cells[partner] and cells[extra], "the whole group pulses once")

    game = copy(initial)
    game.objects[partner] = 0
    before = copy(game)
    assert(move(game, direction) and game.objects[meeting] == 19)
    assert(not selected(effects.record(nil, before, game, 12.1), "stars"), "a lone star does not pulse")
  end
end

local function firstCharge()
  local start = fixture.board(13)
  start.ground[14], start.ground[15] = 27, 27
  local game = copy(start)
  local state = effects.record(nil, start, game, 10)
  assert(not selected(state, "charge"), "no burst before the pickup")
  assert(move(game, 2) and not game.lost and bit.band(game.powers, rules.SHOVEY_CHARGED) ~= 0)
  state = effects.record(state, start, game, 10.1)
  local charge = assert(selected(state, "charge"), "the pickup bursts")
  assert(charge.at == 14 and charge.start == 10.1)
  local chargeRings, color = 0, 0
  local function draw() end
  love = { graphics = {
    setColor = function(red, green, blue)
      color = math.floor(red * 255 + 0.5) * 65536 + math.floor(green * 255 + 0.5) * 256 + math.floor(blue * 255 + 0.5)
    end,
    circle = function(mode)
      if mode == "line" and color == 0x87ebff then chargeRings = chargeRings + 1 end
    end,
    line = draw, polygon = draw,
  } }
  local grid = board.layout(0, 0, 240, 400, false, true)
  effects.draw({}, grid, state, game, 10.1)
  assert(chargeRings == 1, "the pickup draws a charge ring")
  state = effects.record(state, copy(game), game, 10.2)
  assert(selected(state, "charge") == charge, "an unchanged frame keeps the original burst")
  local before = copy(game)
  assert(move(game, 2) and game.lost, "a second touch loses")
  state = effects.record(state, before, game, 10.3)
  assert(state.shock == 10.3 and effects.playerPose(state, game.player, 10.3).at == 15,
    "the fatal touch starts the shock effect")
  effects.draw({}, grid, state, game, 10.3)
  assert(chargeRings == 1, "the loss suppresses the remaining pickup ring")

  game = copy(start)
  state = effects.record(nil, start, game, 10.4)
  assert(not selected(state, "charge"), "restarting with a fresh effects state clears the burst")
  assert(move(game, 2))
  assert(selected(effects.record(state, start, game, 10.5), "charge"), "a fresh touch bursts again")
  game = copy(start)
  assert(move(game, 2))
  before = copy(game)
  state = effects.record(nil, start, game, 11)
  assert(move(game, 3))
  state = effects.record(state, before, game, 11.1)
  assert(selected(state, "charge") and not game.lost, "two moves before drawing preserve the pickup")
  assert(not selected(effects.record(nil, copy(game), game, 12), "charge"), "an already charged save never bursts")
  game.level, game.moves = game.level + 1, game.moves + 1
  assert(not selected(effects.record(nil, copy(game), game, 12.1), "charge"), "a newly loaded level never bursts")
end

local function wallPictures()
  local center = 100
  local kinds = { 12, 14, 62, 63, 76, 95, 96, 97, 98, 127, 128, 129, 130, 164 }
  local masks = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19, 23, 27, 31, 38, 39, 46,
    47, 55, 63, 76, 77, 78, 79, 95, 110, 111, 127, 137, 139, 141, 143, 155, 159, 175, 191, 205, 207, 223, 239, 255 }
  for _, kind in ipairs(kinds) do
    for _, mask in ipairs(masks) do
      local game = fixture.board(200)
      game.ground[center], game.tiles[center] = kind, kind
      for side = 0, 3 do
        local at, other = neighbor(center, side), (side + 1) % 4
        if bit.band(mask, 2 ^ side) ~= 0 then
          game.ground[at], game.tiles[at] = 12, 12
          if bit.band(mask, 2 ^ other) ~= 0 and bit.band(mask, 16 * 2 ^ side) == 0 then
            local diagonal = neighbor(at, other)
            game.ground[diagonal], game.tiles[diagonal] = 12, 12
          end
        end
      end
      local sides, corners = mask % 16, math.floor(mask / 16)
      local turned = math.floor(sides / 2) + 8 * (sides % 2) + 16 * (math.floor(corners / 2) + 8 * (corners % 2))
      local portrait = board.KindSprite(game, kind, center, 0, false)
      local landscape = board.KindSprite(game, kind, center, 0, true)
      local material = kind == 63 and 12 or kind
      assert(portrait == "wall-" .. material .. "-" .. mask and atlas["portrait/" .. portrait], "portrait wall atlas arrangement")
      assert(landscape == "wall-" .. material .. "-" .. turned and atlas["landscape/" .. landscape], "rotated wall atlas arrangement")
      if kind == 63 then
        assert(board.WallOverlay(game, kind, center, false) == "moss-edge-0", "moss tapers into ordinary masonry")
      end
    end
  end
  local game = fixture.board(200)
  local right = neighbor(center, 2)
  game.ground[center], game.tiles[center], game.ground[right], game.tiles[right] = 63, 63, 63, 63
  assert(board.WallOverlay(game, 63, center, false) == "moss-edge-4", "moss connects to matching material")
  assert(board.WallOverlay(game, 63, center, true) == "moss-edge-2", "moss material mask follows landscape")
  local walls = {}
  local layers = board.layers(game, 0, false, walls)
  assert(board.mossEdge(layers, game, center, false) == "moss-edge-4", "a drawn board keeps its moss edges")
  local before = copy(game)
  game.ground[right], game.tiles[right] = 12, 12
  layers = board.afterMove(layers, before, game, 0, false, walls) or board.layers(game, 0, false, walls)
  assert(board.mossEdge(layers, game, center, false) == "moss-edge-0", "a changed wall renews its moss edges")
  before.ground, before.tiles = copy(game).ground, copy(game).tiles
  local moss = layers.moss
  layers = assert(board.afterMove(layers, before, game, 0, false, walls), "an unchanged board keeps its layers")
  assert(layers.moss == moss, "an unchanged board keeps its moss edges")
  before.objects = copy(game).objects
  game.objects[150] = 9
  layers.changes, layers.steps = 0, 0
  layers.moss[center] = "kept"
  local pressed = walls.pressed
  layers = assert(board.afterMove(layers, before, game, 0, false, walls), "a push keeps the layers")
  assert(board.mossEdge(layers, game, center, false) == "kept", "a push that moves no wall keeps the moss edges")
  assert(layers.changes == 0 and layers.steps == 1, "object-only changes reuse terrain")
  assert(walls.pressed == pressed, "a push away from buttons keeps the pressed colours")
  game.objects[150] = 0
  game.ground[center], game.tiles[center], game.ground[right], game.tiles[right] = 12, 12, 14, 14
  assert(board.KindSprite(game, 12, center, 0, false) == "wall-12-4", "closed button wall joins")
  game.ground[150] = 13
  layers = board.layers(game, 0, false, walls)
  layers.changes, layers.moss = 0, { [center] = "stale" }
  before = copy(game)
  game.objects[150] = 9
  assert(board.afterMove(layers, before, game, 0, false, walls))
  assert(board.mossEdge(layers, game, center, false) ~= "stale", "a push that opens a wall renews the moss edges")
  assert(layers.changes == 1 and layers[1][center] == "wall-12-0", "opening a wall renews terrain")
  assert(walls.pressed[0], "pushing onto a button opens the matching wall")
  before = copy(game)
  game.ground[151], game.objects[151] = 13, 9
  assert(board.afterMove(layers, before, game, 0, false, walls))
  for at = 150, 151 do
    before = copy(game)
    game.objects[at] = 0
    assert(board.afterMove(layers, before, game, 0, false, walls))
    assert((walls.pressed[0] == true) == (at == 150), "only the last release closes a shared wall")
  end
  game.objects[150] = 9
  assert(board.KindSprite(game, 12, center, 0, false) == "wall-12-0", "lowered button wall leaves an exposed edge")
  game.ground[right] = 105
  assert(board.KindSprite(game, 12, center, 0, false) == "wall-12-0", "open door leaves an exposed edge")
  for _, kind in ipairs({ 4, 5, 6, 47, 48, 49 }) do
    for _, floor in ipairs({ 0, 60, 61, 77, 78, 99, 100, 101, 102, 103, 162, 163 }) do
      game = fixture.board(200)
      for at = 0, rules.SHOVEY_CELLS - 1 do game.tiles[at] = floor end
      game.ground[center], game.tiles[center] = kind, kind
      for _, wide in ipairs({ false, true }) do
        local layers = board.layers(game, 0, wide)
        assert(layers[1][center] == board.KindSprite(game, floor, center, 0, wide) and
          layers[2][center] == board.KindSprite(game, kind, center, 0, wide), "pit matches its surrounding floor")
      end
    end
  end
end

local function lavaFrames()
  local game = fixture.board(200)
  for _, at in ipairs({ 50, 51, 52, 62, 64, 74, 75, 76 }) do
    game.tiles[at], game.ground[at] = rules.SHOVEY_LAVA, rules.SHOVEY_LAVA
  end
  game.ground[101], game.decorations[101] = 22, 24
  game.tiles[102], game.objects[102] = 41, 42
  for index = 0, 11 do
    local at = 120 + index
    game.tiles[at], game.ground[at], game.light_from[at] = 64, rules.SHOVEY_FISH + index % 3, index % 4
  end
  local tiles, reads = game.tiles, 0
  for _, wide in ipairs({ false, true }) do
    local edge = { previous = game }
    local layers = board.crossingLayers(edge, 0, wide)
    for _, now in ipairs({ 0.01, 0.1, 0.65, 2 / 3, 0.68, 1.34, 2, 2.67, 8.05 }) do
      game.tiles = setmetatable({}, { __index = function(_, at)
        reads = reads + 1
        return tiles[at]
      end })
      assert(board.crossingLayers(edge, now, wide) == layers)
      game.tiles = tiles
      local fresh = board.layers(game, now, wide)
      for layer = 1, 4 do
        for at = 0, rules.SHOVEY_CELLS - 1 do assert(layers[layer][at] == fresh[layer][at]) end
      end
    end
  end
  print("Terrain reads for lava, sensors and fish across 18 animation updates", reads)
  assert(reads == 0)
end

local function wander()
  local game = { level = 1, player = 0, ground = {}, objects = {}, light_from = {} }
  for at = 0, rules.SHOVEY_CELLS - 1 do
    game.ground[at], game.objects[at], game.light_from[at] = 12, 0, 4
  end
  -- One blocked animal, one that can only move to an earlier cell.
  game.ground[50], game.ground[100], game.ground[99] = rules.SHOVEY_DOG, rules.SHOVEY_DOG, 0
  local state = { list = {}, glides = {}, animalDue = { [50] = 2, [100] = 1 } }
  local _, moved = effects.wander(state, game, 0)
  assert(not moved and state.nextAnimal == 1)
  local _, stepped, steps = effects.wander(state, game, 1)
  assert(stepped and steps[99] == 100 and state.glides[99].from == 100)
  assert(state.nextAnimal == math.min(state.animalDue[99], 2))
  effects.wander(state, game, 2)
  assert(state.nextAnimal == 2 and not state.animalDue[50])
  effects.wander(state, game, 2.01)
  assert(state.animalDue[50] > 2.01 and state.nextAnimal > 2.01)
  local fresh = {}
  for at = 0, rules.SHOVEY_CELLS - 1 do fresh[at] = 12 end
  fresh[80], game.ground = rules.SHOVEY_DOG, fresh
  effects.wander(state, game, 2.02)
  assert(state.animalDue[80] == state.nextAnimal and state.nextAnimal > 2.02)
end

-- Compare the indexed path with the same boards without actor metadata.
local function actorEffects()
  local campaign = fixture.campaign()
  local shooter, checks = rules.ShoveyShooter, 0
  local function counted(kind) checks = checks + 1; return shooter(kind) end
  local full, indexed, steady = 0, 0, 0
  for level = 1, campaign.count do
    local before = {}
    assert(rules.ShoveyLoadData(before, level, campaign.boards[level]))
    local after = copy(before)
    after.moves = 1
    rules.ShoveyShooter = counted
    checks = 0
    effects.record(nil, before, after, 1)
    indexed = indexed + checks
    checks = 0
    local actual = effects.record(nil, before, after, 1, rules.ShoveyChanges(before, after))
    local skipped = rules.SHOVEY_CELLS - #before.shooters
    local steadyChecks = checks
    steady = steady + checks
    before.noAnimals, before.shooters = nil, nil
    checks = 0
    local expected = effects.record(nil, before, after, 1)
    -- Both paths also check the same cells along firing lines.
    assert(checks - steadyChecks == skipped)
    full = full + checks
    rules.ShoveyShooter = shooter
    assert(#actual.list == #expected.list)
    for i, entry in ipairs(expected.list) do
      local got = actual.list[i]
      assert(got.kind == entry.kind and got.at == entry.at and got.to == entry.to and got.cells == entry.cells)
    end
  end
  print("Campaign effect shooter checks, full, indexed and steady", full, indexed, steady)
  assert(steady < indexed and indexed < full)
  local before = fixture.board(13)
  before.ground[15], before.ground[20] = rules.SHOVEY_CRACKED_WALL, rules.SHOVEY_SHOOTER_LEFT
  rules.ShoveyCheckActors(before)
  local after = copy(before)
  after.ground[15], after.moves = 0, 1
  local state = effects.record(nil, before, after, 1, rules.ShoveyChanges(before, after))
  assert(state.list[1].kind == "blast" and state.list[2].kind == "enemy")
end

actorEffects()

lavaFrames()
wander()
starts()
starMerges()
firstCharge()
wallPictures()
print("Board effects: star starts, merges, charge and shock, connected atlas frames and floor layers passed")
os.exit(0)
