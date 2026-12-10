local rules = require("../puzzle/rules")
local classic = {}
local cellCount = rules.SHOVEY_CELLS

-- The walker and changes from the loaded board identify a Classic state.
-- Move and teleport counters are bookkeeping and never affect a rule.
function classic.key(game, root)
  local facing = bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 and game.direction or 0
  local fields = { string.char(game.player, facing, game.powers, game.keys) }
  for at = 0, cellCount - 1 do
    local ground, object, light = game.ground[at], game.objects[at], game.light_from[at]
    if ground ~= root.ground[at] or object ~= root.objects[at] or light ~= root.light_from[at] then
      fields[#fields + 1] = string.char(at, ground, object, light)
    end
  end
  return table.concat(fields)
end

function classic.decode(key, root)
  local game = rules.ShoveyCopy(root)
  game.player, game.direction, game.powers, game.keys = string.byte(key, 1, 4)
  for offset = 5, #key, 4 do
    local at, ground, object, light = string.byte(key, offset, offset + 3)
    game.ground[at], game.objects[at], game.light_from[at] = ground, object, light
  end
  return game
end

return classic
