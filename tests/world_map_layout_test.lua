local fixture = require("./test_support")
local layout = require("../game/map/world_map_layout")
local route = require("../game/map/world_map_progression")

love = { filesystem = { read = fixture.read } }
local data = layout.data()
local graph, zoom = data.graph, data.zoom
assert(zoom == 1.33 and #graph.edges == 176 and #graph.forks == 2, "authored scale and graph counts")
local function distance(x, y, otherX, otherY)
  return math.sqrt((x - otherX) ^ 2 + (y - otherY) ^ 2)
end

for _, name in ipairs({ "portrait", "landscape" }) do
  local wide = name == "landscape"
  local worldX, worldY, width, height = layout.worldBounds(wide, zoom)
  assert(#data.nodes[name] == 175, "175 authored destinations")
  for index, edge in ipairs(graph.edges) do
    assert(#data.rails[name][index] == 33, "all 33 authored samples are present")
    local startX, startY = layout.position(edge[1], wide, zoom)
    local endX, endY = layout.position(edge[2], wide, zoom)
    local x, y = layout.rail(index, 1, wide, zoom)
    assert(distance(startX, startY, x, y) < 0.01, "rail starts at its node")
    local length = 0
    for sample = 2, 33 do
      local nextX, nextY = layout.rail(index, sample, wide, zoom)
      length = length + distance(x, y, nextX, nextY)
      x, y = nextX, nextY
    end
    assert(distance(endX, endY, x, y) < 0.01, "rail ends at its node")
    assert(length >= distance(startX, startY, endX, endY) - 0.01, "rail covers the distance between nodes")
    local found = false
    for _, to in ipairs(route.successors(edge[1], 175)) do found = found or to == edge[2] end
    assert(found, "authored edge is in the playable campaign graph")
  end

  local scenes = data.scenes
  for index = 1, #scenes - 1 do
    local a = scenes[index][name].world_bounds_before_zoom
    local b = scenes[index + 1][name].world_bounds_before_zoom
    local overlap = wide and a[1] + a[3] - b[1] or b[2] + b[4] - a[2]
    assert(overlap == 128 and overlap == data.overlap_native_pixels, "adjacent painted scenes overlap by 128 native pixels")
  end
  local first = scenes[1][name].world_bounds_before_zoom
  local last = scenes[#scenes][name].world_bounds_before_zoom
  if wide then
    assert(worldX == first[1] * zoom and worldY == last[2] * zoom and height == last[4] * zoom and
      math.abs(worldX + width - (last[1] + last[3]) * zoom) < 0.01, "landscape world matches the painted extents")
  else
    assert(worldX == last[1] * zoom and worldY == last[2] * zoom and width == last[3] * zoom and
      math.abs(worldY + height - (first[2] + first[4]) * zoom) < 0.01, "portrait world matches the painted extents")
  end
  for level = 1, 175 do
    local x, y = layout.position(level, wide, zoom)
    assert(x >= worldX + 28 and y >= worldY + 64 and x <= worldX + width - 28 and y <= worldY + height - 28,
      "destination bounds for level " .. level)
    for other = level + 1, 175 do
      local otherX, otherY = layout.position(other, wide, zoom)
      assert(distance(x, y, otherX, otherY) >= 80.1, "circles keep space between levels " .. level .. " and " .. other)
    end
  end
  assert(not pcall(layout.position, 0, wide, zoom) and not pcall(layout.position, 176, wide, zoom),
    "invalid levels are refused")
end
print("World map: 175 destinations, all authored rails, 128-pixel overlaps, extents and spacing passed in both orientations")
os.exit(0)
