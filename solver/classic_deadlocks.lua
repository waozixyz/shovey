local rules = require("../rules")
local deadlocks = {}

local function trailWall(kind, waterMayBridge)
  return kind == 12 or kind == 63 or (kind == 64 and not waterMayBridge) or
    rules.ShoveyDrop(kind) or kind == 76 or rules.ShoveyBlockingDecoration(kind) or
    (kind >= 95 and kind <= 98) or kind == rules.SHOVEY_CAVE_WALL or rules.ShoveyShooter(kind)
end

-- Reverse a push from every pit or painter. Doors, crates and color changes
-- remain optimistic, and a crate can still turn water into a bridge.
function deadlocks.trailBallsBlocked(game)
  if bit.band(game.powers, rules.SHOVEY_TRAIL) == 0 then return false end
  local live, queue, balls = {}, {}, {}
  local waterMayBridge = false
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local object, ground = game.objects[at], game.ground[at]
    if rules.ShoveyBallColor(object) > 0 then balls[#balls + 1] = at end
    if rules.ShoveyCrate(object) then waterMayBridge = true end
    if rules.ShoveyPitColor(ground) > 0 or rules.ShoveyPaintColor(ground) > 0 then
      live[at] = true
      queue[#queue + 1] = at
    end
  end
  if #balls == 0 then return false end
  local head = 1
  while head <= #queue do
    local to = queue[head]
    head = head + 1
    for side = 0, 3 do
      local from = rules.ShoveyNeighbor(to, side)
      local behind = rules.ShoveyNeighbor(from, side)
      if behind >= 0 and not live[from] then
        local ground = game.ground[from]
        if not trailWall(ground, waterMayBridge) and ground ~= 7 and ground ~= 8 and ground ~= 11 and
          not rules.ShoveyColorPortal(ground) and not trailWall(game.ground[behind], waterMayBridge) then
          live[from] = true
          queue[#queue + 1] = from
        end
      end
    end
  end
  for _, at in ipairs(balls) do
    if not live[at] then return true end
  end
  return false
end

return deadlocks
