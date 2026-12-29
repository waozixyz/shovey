-- Compare the same 0.55 second slide at 60 Hz, including the first build.
local board = require("../../game/play/shovey_board")
local engine = require("../../game/puzzle/engine")
local rules = require("../../game/puzzle/rules")
local campaign = require("../../tests/test_support").campaign()
local game = {}
local function check()
  local edge = { previous = game }
  for _, landscape in ipairs({false, true}) do
    local old = edge.layers
    for i = 0, 32 do
      local now = 0.4 + i / 60
      local fresh = board.layers(game, now, landscape)
      local layers = board.crossingLayers(edge, now, landscape)
      if i == 0 then assert(layers ~= old) else assert(layers == old) end
      old = layers
      for layer = 1, 4 do
        for at = 0, rules.SHOVEY_CELLS - 1 do assert(layers[layer][at] == fresh[layer][at]) end
      end
      assert(table.concat(layers.boats, ",") == table.concat(fresh.boats, ","))
    end
  end
end
assert(engine.ShoveyLoad(campaign, game, 1))
assert(#board.layers(game, 0, false).animated > 0)
check()
local secret = require("../../game/play/secret_travel")
assert(engine.ShoveyLoad(campaign, game, secret.CHEST_PARENT_LEVEL))
game.player, game.direction = 7 * rules.SHOVEY_WIDTH, 0
assert(secret.edge(campaign, game, nil, 0))
print("Departing level", game.level)
check()
local function sample(reuse)
  local edge = { previous = game }
  local start = os.clock()
  for i = 0, 32 do
    local now = 0.4 + i / 60
    if reuse then board.crossingLayers(edge, now, false) else board.layers(game, now, false) end
  end
  return (os.clock() - start) * 1000
end
for pair = 1, 5 do
  local fresh, kept
  if pair % 2 == 1 then fresh = sample(false); kept = sample(true)
  else kept = sample(true); fresh = sample(false) end
  print("33 frames CPU ms fresh / kept", fresh, kept)
end
os.exit(0)
