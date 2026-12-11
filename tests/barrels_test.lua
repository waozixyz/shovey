-- The existing barrel regression checks use the current production rules.
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local board = require("../game/play/shovey_board")
local api = require("../tools/solver/classic_api")
local solver = require("../game/solver/solver")

local function empty()
  local game = { player = -1, level = 1, direction = 1, powers = 0, keys = 0,
    moves = 0, won = false, lost = false, teleports = 0, finale_level = -1 }
  for _, name in ipairs({ "objects", "ground", "tiles", "decorations", "light_from" }) do
    game[name] = {}
    for at = 0, 239 do game[name][at] = 0 end
  end
  return game
end

for kind = 0, 166 do
  for direction = 0, 3 do
    for power = 0, 31 do
      local crate = empty()
      crate.player = rules.ShoveyNeighbor(100, (direction + 2) % 4)
      crate.powers = power
      crate.objects[100] = 9
      crate.ground[rules.ShoveyNeighbor(100, direction)] = kind
      local barrel = rules.ShoveyCopy(crate)
      barrel.objects[100] = rules.SHOVEY_BARREL
      assert(rules.ShoveyMove(crate, direction) == rules.ShoveyMove(barrel, direction),
        "barrel and crate disagree on a move")
      for _, name in ipairs({ "player", "powers", "keys", "moves", "won", "lost", "teleports" }) do
        assert(crate[name] == barrel[name], "barrel scalar differs: " .. name)
      end
      for at = 0, 239 do
        local object = barrel.objects[at]
        if object == rules.SHOVEY_BARREL then object = 9 end
        assert(crate.objects[at] == object and crate.ground[at] == barrel.ground[at] and
          crate.tiles[at] == barrel.tiles[at], "barrel board differs")
      end
    end
  end
end
print("Barrel parity: all 167 destinations, four headings and 32 powers passed")

local function layers()
  local cells = {}
  for at = 1, 720 do cells[at] = 0 end
  return cells
end

local function encode(cells)
  local hex = {}
  for _, kind in ipairs(cells) do hex[#hex + 1] = string.format("%02x", kind) end
  return table.concat(hex)
end

local cells = layers()
cells[14], cells[481 + 14] = 10, rules.SHOVEY_BARREL
local data, game = encode(cells), {}
assert(rules.ShoveyLoadData(game, 1, data))
assert(game.objects[14] == rules.SHOVEY_BARREL and game.decorations[14] == 0 and game.ground[14] == 0)
local before = rules.ShoveyCopy(game)
assert(rules.ShoveyMove(game, 2) and game.objects[15] == rules.SHOVEY_BARREL)
assert(rules.ShoveyEvent(before, game) == rules.SHOVEY_EVENT_PUSH)
before.ground[14], before.ground[15] = rules.SHOVEY_ICE, rules.SHOVEY_ICE
local frames = {}
assert(rules.ShoveyMoveFrames(before, 2, frames, 241) == 1 and
  frames[1].player == 14 and frames[1].objects[15] == rules.SHOVEY_BARREL)
for _, landscape in ipairs({ false, true }) do
  local rendered = board.layers(game, 10, landscape)
  assert(rendered[3][14] == nil and rendered[4][14] == nil, "ghost barrel sprite")
  assert(rendered[4][15] == board.KindSprite(game, rules.SHOVEY_BARREL, 15, 10, landscape))
end
local campaign = { count = 1, boards = { data }, solutions = { "" } }
local restored = {}
assert(engine.ShoveyRestore(campaign, restored, engine.ShoveySave(campaign, game)))
assert(restored.objects[15] == rules.SHOVEY_BARREL and restored.objects[14] == 0)
game.objects[15], game.player, game.moves = 0, 13, 17
game.ground[14], game.decorations[14] = rules.SHOVEY_BARREL, rules.SHOVEY_BARREL
assert(engine.ShoveyRestore(campaign, restored, engine.ShoveySave(campaign, game)))
assert(restored.objects[14] == rules.SHOVEY_BARREL and restored.ground[14] == 0 and
  restored.decorations[14] == 0 and restored.moves == 17)

cells = layers()
for at = 0, 239 do cells[241 + at] = 12 end
for at = 60, 65 do cells[241 + at] = 0 end
cells[62], cells[64], cells[66], cells[61] = 10, 64, 18, 7
cells[481 + 62], cells[481 + 64] = rules.SHOVEY_BARREL, rules.SHOVEY_BARREL
data = encode(cells)
assert(api.load(data, 1) and not api.dead())
for _ = 1, 3 do api.act(2) end
for _ = 1, 4 do api.act(0) end
assert(api.won(), "native adapter barrel route failed")
game = {}
assert(rules.ShoveyLoadData(game, 1, data))
local search = solver.start(game, 200000)
for _ = 1, 1000 do
  if search.status ~= "running" then break end
  solver.step(search, 20000)
end
assert(search.status == "won", "bundled solver barrel route failed")
cells[481 + 62] = rules.SHOVEY_STUMP
assert(rules.ShoveyLoadData(game, 1, encode(cells)))
for _ = 1, 5 do rules.ShoveyMove(game, 2) end
assert(not game.won and game.player == 61, "old-rule proof accepted a required barrel push")
print("Barrel rendering, save migration and both solver engines passed")
