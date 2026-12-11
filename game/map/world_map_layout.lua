-- Authored map geometry is shared with the exporter and its image checks.
local json = require("../puzzle/json")
local layout = {}
local geometry

function layout.data()
  if not geometry then
    geometry = json.decode(assert(love.filesystem.read("assets/shovey/world-map/scenes.json")))
  end
  return geometry
end

local function orientation(wide)
  return wide and "landscape" or "portrait"
end

function layout.position(level, wide, scale)
  local point = layout.data().nodes[orientation(wide)][level]
  assert(point, "unknown world map level " .. tostring(level))
  return point[1] * scale, point[2] * scale
end

function layout.worldBounds(wide, scale)
  local bounds = layout.data().world_bounds_before_zoom[orientation(wide)]
  return bounds[1] * scale, bounds[2] * scale, bounds[3] * scale, bounds[4] * scale
end

function layout.rail(edge, sample, wide, scale)
  local points = layout.data().rails[orientation(wide)][edge]
  assert(points and sample >= 1 and sample <= #points, "unknown world map rail sample")
  local point = points[sample]
  return point[1] * scale, point[2] * scale
end

return layout
