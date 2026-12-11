local island = require("../src/island/lua/island")
local campaign = require("../src/island/lua/island_campaign")
local engine = require("../src/island/lua/island_engine")
local progress = require("../src/island/lua/island_progress")
local records = require("../src/island/lua/island_records")
local art = require("../src/island/lua/island_art")
local map = require("../src/island/lua/island_map")
local theme = require("../game/ui/shovey_theme")

local function noop() end
love = { graphics = { setColor = noop, setLineWidth = noop, setScissor = noop, rectangle = noop, circle = noop, line = noop } }
local painting
art.draw = function(path, x, y, width, height)
  assert(path == "assets/shovey-island/world-map/island-map-portrait.png")
  painting = { x = x, y = y, width = width, height = height }
end
theme.text = noop

local stored = { ["legacy-import.v1"] = "1" }
records.use({
  read = function(name) return stored[name] end,
  write = function(name, value) stored[name] = value; return true end,
})

local function makeView(width, height)
  local view = { now = 0, width = width, height = height, muted = true, targets = {}, sounds = {}, scroll = 0 }
  function view:back() self.left = not island.back(self) end
  island.open(view)
  return view
end

local function mapFrame(view, focus)
  view.targets = {}
  assert(view.island.selector and view.island.mapFocus == focus)
  island.draw(view)
  local node
  for _, target in ipairs(view.targets) do
    local level = type(target.id) == "string" and tonumber(target.id:match("^island%-(%d+)$"))
    if level then
      assert(level <= view.island.progress.unlocked and target.width == 56 and target.height == 56)
      if level == focus then node = target end
      for _, other in ipairs(view.targets) do
        if other ~= target and type(other.id) == "string" and other.id:match("^island%-%d+$") then
          assert((target.x - other.x)^2 + (target.y - other.y)^2 >= 58^2, "island click circles do not overlap")
        end
      end
    end
  end
  assert(node and theme.targetAt(view, node.x + 28, node.y + 28) == node, "the selected island is in the visible map")
  return node
end

assert(campaign.count == 30)
local left, right = 1, 0
local priorX, priorY
for level = 1, campaign.count do
  local point = map.point(level)
  local x, y = point[1], point[2]
  assert(x >= 0.25 and x <= 0.70 and x > 29 / 724 and x < 1 - 29 / 724)
  assert(y > 29 / 2172 and y < 1 - 29 / 2172)
  if priorY then assert(y < priorY and math.abs(x - priorX) < 0.30) end
  if level == 1 then assert(y > 0.90) end
  if level == campaign.count then assert(y < 0.05) end
  left, right = math.min(left, x), math.max(right, x)
  priorX, priorY = x, y
end
assert(right - left < 0.40 and map.point(31)[1] == 0)
local view = makeView(480, 820)
mapFrame(view, 1)
island.key(view, "up")
assert(view.island.mapFocus == 1, "an unopened island cannot be selected")
island.key(view, "return")
mapFrame(view, 1)
assert(not view.island.selector and view.island.game.level == 1)

local keys = { [0] = "left", "up", "right", "down", "f", "t" }
for level = 1, campaign.count do
  assert(view.island.game.level == level and not view.island.game.won and not view.island.selector)
  for letter in campaign.routes[level]:gmatch(".") do
    view.now = view.now + 1
    island.key(view, assert(keys[engine.IslandRouteAction(letter)]))
  end
  assert(view.island.game.won and view.island.progress.completed[level] and not view.island.saveFailed,
    "island " .. level .. " won and saved through the keyboard")
  assert(island.stars(level) == 3 and stored["result." .. level])
  island.key(view, "return")
end
assert(view.island.selector and view.island.mapFocus == 30)
local saved = stored["local.campaign"]
local restored = assert(progress.IslandCampaignRestore(campaign, saved))
assert(restored.unlocked == campaign.count and restored.completed[1] and restored.completed[30])

for _, width in ipairs({ 320, 480, 900 }) do
  view = makeView(width, 820)
  mapFrame(view, 30)
  assert(view.island.mapCross == (width < 512))
  assert(painting.height == painting.width * 3 and painting.x <= math.max(0, (width - painting.width) / 2))
  island.pan(view, 100, -100)
  island.draw(view)
  assert(view.island.mapFocus == 30 and view.island.mapScroll >= 0)
  island.key(view, "down")
  local node = mapFrame(view, 29)
  node.action()
  island.key(view, "return")
  mapFrame(view, 29)
  assert(not view.island.selector and view.island.game.level == 29 and view.island.game.moves == 0)
  island.key(view, "escape")
  assert(view.island.selector and not view.left)
  island.key(view, "escape")
  assert(view.left, "leaving the map returns to the parent cover")
  stored["local.campaign"] = saved
end

print("Island delivery: all 30 keyboard clears, persistent scores and progress, locked selection and three map sizes passed")
os.exit(0)
