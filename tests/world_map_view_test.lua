local fixture = require("./test_support")
local theme = require("../game/ui/shovey_theme")
local map = require("../game/map/world_map_view")
local camera = require("../game/map/world_map_camera")
local locales = require("../game/i18n/locales")
local layout = require("../game/map/world_map_layout")
local route = require("../game/map/world_map_progression")
local graph = require("../game/map/world_map_graph")

local pictures, captions = {}, {}
local function noop() end
love = { filesystem = { read = function(path)
  if path == "language" then return "en" end
  return fixture.read(path)
end }, graphics = {
  circle = noop, rectangle = noop, setColor = noop, setLineWidth = noop, setScissor = noop, setFont = noop,
  newImage = function(path)
    return { path = path, setFilter = noop, getWidth = function() return 32 end, getHeight = function() return 32 end }
  end,
  newFont = function(size)
    return { getWidth = function(_, text) return #text * size / 2 end, getHeight = function() return size end }
  end,
  draw = function(image) pictures[#pictures + 1] = image.path end,
  printf = function(text) captions[text] = true end,
} }
locales.load()

local function paint(view)
  view.targets, pictures, captions = {}, {}, {}
  map.draw(view)
end

local function target(view, level)
  for _, item in ipairs(view.targets) do if item.id == "map-level-" .. level then return item end end
end

local function select(view, item)
  assert(item and item.width == 56 and item.height == 56)
  local x, y = item.x + 28, item.y + 28
  assert(theme.targetAt(view, x, y) == item, "the drawn node is the pointer target")
  item.action()
end

local function new(width, height, landscape, level, unlocked, completed)
  local view = { width = width, height = height, landscape = landscape, now = 1, targets = {},
    game = { level = level }, campaign = { count = 175 }, progress = { unlocked = unlocked, completed = completed or {} } }
  function view:play(number, fromLevels)
    assert(fromLevels and route.available(self.progress, number, self.campaign.count))
    self.activated = number
  end
  map.open(view)
  paint(view)
  return view
end

for _, width in ipairs({ 280, 320, 360, 390, 430, 480, 540, 600 }) do
  for _, landscape in ipairs({ false, true }) do
    local height = math.floor(width * 1.65)
    local view = landscape and new(height, width, true, 1, 1) or new(width, height, false, 1, 1)
    assert(view.mapLevel == 1 and #pictures >= 2 and not captions["★"])
    assert(not target(view, 2) and not target(view, 1001) and not target(view, 1003))
    assert(theme.targetAt(view, -1000, -1000) == nil)
    local first = assert(target(view, 1))
    local beforeX, beforeY = view.mapX, view.mapY
    select(view, first)
    assert(not view.activated and view.mapLevel == 1)
    view.now = 2
    select(view, first)
    assert(not view.activated, "an expired tap starts a new selection")
    view.now = 2.2
    select(view, first)
    assert(view.activated == 1 and view.mapX == beforeX and view.mapY == beforeY)
    map.key(view, "right")
    assert(view.mapLevel == 1, "keyboard skips locked nodes")

    map.pan(view, 1000000, 1000000)
    assert(view.mapX == 0 and view.mapY == 0 and view.mapLevel == 1)
    map.pan(view, -1000000, -1000000)
    local _, _, artWidth, artHeight = layout.worldBounds(landscape, 1)
    local scale = landscape and view.height / artHeight or math.max(0.41, view.width / artWidth)
    assert(math.abs(view.mapX - math.max(0, artWidth * scale - view.width)) < 0.001)
    assert(math.abs(view.mapY - math.max(0, artHeight * scale - (view.height - 112))) < 0.001)
    assert(view.mapLevel == 1, "browsing does not change the selected level")
  end
end

for _, fork in ipairs(graph.forks) do
  local view = new(390, 700, false, fork.entry, fork.entry, { [fork.entry] = true })
  assert(view.mapLevel == fork.left and route.choice(view.progress, fork.entry, view.campaign.count))
  assert(route.label(fork.left):match("%-A1$") and route.label(fork.right):match("%-B1$"))
  map.key(view, "right")
  assert(view.mapLevel == fork.right, "the alternative unlocked branch is selectable")
  paint(view)
  assert(target(view, fork.right), "keyboard reveal frames the actual branch node")
  map.key(view, "return")
  assert(view.activated == fork.right)
end

for _, wide in ipairs({ false, true }) do
  local browsed = wide and new(900, 390, true, 2, 2) or new(390, 700, false, 2, 2)
  local startX, startY = browsed.mapX, browsed.mapY
  map.wheel(browsed, 0, 0.3, 25)
  assert(browsed.mapX ~= startX or browsed.mapY ~= startY)
  map.wheel(browsed, 0, -0.3, browsed.width - 25)
  assert(math.abs(browsed.mapX - startX) < 0.001 and math.abs(browsed.mapY - startY) < 0.001 and browsed.mapLevel == 2)

  local links = layout.data().graph.edges
  for index, fork in ipairs(graph.forks) do
    local left = layout.position(fork.left, wide, 1)
    local right = layout.position(fork.right, wide, 1)
    for _, side in ipairs({ -1, 1 }) do
      local cursor = { branches = {}, past = 0 }
      local expected = (side < 0) == (left <= right) and fork.left or fork.right
      camera.move(cursor, fork.entry, 175, wide, 1, 30, side)
      local edge = cursor.edge
      local x, y = camera.point(cursor, wide, 1)
      assert(links[edge][1] == fork.entry and links[edge][2] == expected)
      camera.move(cursor, fork.entry, 175, wide, 1, 5, -side)
      assert(cursor.edge == edge, "moving the pointer cannot switch arms mid-rail")
      camera.move(cursor, fork.entry, 175, wide, 1, -5, -side)
      local returnedX, returnedY = camera.point(cursor, wide, 1)
      assert(math.abs(x - returnedX) < 0.001 and math.abs(y - returnedY) < 0.001)
      camera.move(cursor, fork.entry, fork.merge, wide, 1, 100000, side)
      assert(links[cursor.edge][2] == fork.merge and cursor.past > 0)
      local distance = cursor.past + 10
      camera.move(cursor, fork.entry, fork.merge, wide, 1, -distance, -side)
      local last = links[cursor.edge][1]
      local branch = expected == fork.left and 1 or 2
      assert(cursor.branches[index] == branch and cursor.past == 0 and cursor.t < 1)
      assert((last < fork.right) == (branch == 1), "reversing through a merge follows the original arm")
    end
  end
end

local view = new(900, 390, true, 174, 175, { [174] = true })
assert(view.mapLevel == 175)
map.key(view, "left")
paint(view)
assert(view.mapLevel == 174 and captions["★"] and target(view, 174))
map.key(view, "right")
paint(view)
assert(view.mapLevel == 175 and target(view, 175))
print("World map view: sixteen viewports, pan bounds, double taps, locks, both fork rails, reversal and final focus passed")
os.exit(0)
