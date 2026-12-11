-- Port of the original solver behavior fixture. The CLI route comes from
-- its unchanged 15-second, 128-MiB greedy search and is replayed here.
local api = require("../tools/solver/classic_api")
local rules = require("../game/puzzle/rules")
local fixture = require("./test_support")
local levels = require("../game/puzzle/levels")
local json = require("../game/puzzle/json")
local process = require("ziran/process")

local function board()
  local layers = { {}, {}, {} }
  for layer = 1, 3 do
    for at = 0, 239 do layers[layer][at] = 0 end
  end
  return layers
end
local function load(layers)
  return api.load(fixture.hex(layers[1]) .. fixture.hex(layers[2]) .. fixture.hex(layers[3]), 1)
end

local water = board()
for at = 0, 239 do water[1][at] = 12 end
for index, kind in ipairs({ 10, 9, 64, 9, 64, 1, 4, 7 }) do water[1][60 + index] = kind end
for trail = 0, 1 do
  assert(load(water), "water board loads")
  if trail == 1 then api.state().powers = bit.bor(api.state().powers, rules.SHOVEY_TRAIL) end
  for step = 1, 7 do
    assert(not api.dead(), "water route is not dead early")
    assert(api.act(2), "water route step is accepted")
  end
  assert(api.won(), "both crates bridge the water")
  assert(api.state().ground[63] == rules.SHOVEY_FLOATING_CRATE and
    api.state().ground[65] == rules.SHOVEY_FLOATING_CRATE, "both crates float in the water")
end
water[1][62], water[1][64] = 0, 0
assert(load(water) and api.dead(), "without crates the ball is trapped")

local paint = board()
paint[1][13], paint[1][70] = 10, 7
assert(load(paint), "paint board loads")
local game = api.state()
game.objects[58], game.objects[59] = 3, 2
game.ground[60], game.ground[61] = 6, 17
assert(not api.dead(), "the blue ball can still be painted green")
game.ground[61] = 0
assert(api.dead(), "spending the last green paint dooms blue")
game.objects[59] = 0
assert(not api.dead(), "without the blue ball nothing is doomed")
for _, door in ipairs({ 14, 92, 104, 105, 107, 110, 113, 116, 117, 118, 119,
    120, 121, 123, 124, 125, 126, 127, 128, 129, 130 }) do
  assert(not api.permanentWall(door), "doors and moss are not permanent walls")
end
assert(not api.permanentWall(62), "a bomb can break a cracked wall")
assert(api.permanentWall(65), "nothing can fill the abyss")

local focusedBoard = board()
for at = 0, 239 do
  local x, y = at % 12, math.floor(at / 12)
  if x == 0 or x == 11 or at < 12 or at >= 228 or (y == 2 and x ~= 8) then
    focusedBoard[2][at] = 12
  end
end
for index, at in ipairs({ 13, 17, 22, 122 }) do
  focusedBoard[1][at] = ({ 10, 9, 7, 9 })[index]
end
assert(load(focusedBoard), "focus board loads")
local focus = api.focus()
assert(focus[17] and not focus[122], "only the crate on the goal route is in focus")
api.setWalker(16 * 4); api.reset()
assert(api.actionCost(2) == 1, "pushing the objective crate costs one")
api.setWalker(123 * 4); api.reset()
assert(api.actionCost(0) > 1, "pushing a spare crate costs more")
assert(api.act(0) and api.state().objects[121] == 9, "the spare crate can still be pushed")

local function replay(data, route)
  assert(#data == 1440 and api.load(data, 1), "saved board loads")
  local dead = false
  for at = 1, #route do
    if api.won() then break end
    dead = dead or api.dead()
    local action = string.find("0123ft", string.sub(route, at, at), 1, true)
    assert(action, "valid saved route action")
    api.act(action - 1)
  end
  assert(api.won(), "saved route wins")
  assert(not dead, "winning route is not pruned as a deadlock")
end
local campaign = fixture.campaign()
local checked = 0
for level = 1, campaign.count do
  local data = levels.ShoveyLevelData(campaign, level)
  local route = levels.ShoveyLevelSolution(campaign, level)
  if #route > 0 then replay(data, route); checked = checked + 1 end
end
assert(checked > 100, "more than 100 saved routes replayed")
local output = assert(process.env("SHOVEY_SOLVER_ROUTE_FILE"), "run through tests/run_lua_test.sh")
local candidate = json.decode(fixture.read(output))
local spare = json.decode(fixture.read("tests/fixtures/spare-crates.json"))
assert(candidate.board == spare.board, "the solver solved the actual spare-crate board")
replay(spare.board, candidate.route)
print("Solver: water bridges, paint resources, door/crate deadlocks, objective focus, saved routes and spare crates passed")
