local fixture = require("./test_support")
local theme = require("../game/ui/shovey_theme")
local map = require("../game/map/world_map_view")
local camera = require("../game/map/world_map_camera")
local locales = require("../game/i18n/locales")
local layout = require("../game/map/world_map_layout")
local route = require("../game/map/world_map_progression")
local graph = require("../game/map/world_map_graph")
local engine = require("../game/puzzle/engine")
local account = require("../game/profile/account")
local progress = require("../game/profile/progress")
local results = require("../game/profile/level_results")

local pictures, captions, discoveries, stars = {}, {}, {}, {}
local drawText = theme.text
function theme.text(text, x, y, width, height, size, align, color, bold)
  if text == "★" then stars[#stars + 1] = { x = x, y = y, width = width, color = color } end
  drawText(text, x, y, width, height, size, align, color, bold)
end
local function noop() end
love = { filesystem = { read = function(path)
  if path == "language" then return "en" end
  if path:match("^local%.secret") then return discoveries[path] end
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
  view.targets, pictures, captions, stars = {}, {}, {}, {}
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

local function new(width, height, landscape, level, unlocked, completed, campaign)
  local view = { width = width, height = height, landscape = landscape, now = 1, targets = {},
    game = { level = level }, campaign = campaign or { count = 175 }, progress = { unlocked = unlocked, completed = completed or {} } }
  function view:play(number, fromLevels)
    assert(fromLevels and route.available(self.progress, number, self.campaign.count))
    self.activated = number
  end
  function view:open(page) self.opened = page end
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

local private = io.open("levels/secret.json", "rb")
local privateCampaign = private and fixture.campaign(private:read("*a"))
if private then private:close() end
local publicCampaign = fixture.campaign()
local owner = string.rep("a", 64)
account.install({ records = function()
  return '{"status":"done","game_progress":"account-v1","account":"' .. owner .. '"}'
end })
account.pump()
assert(account.owner() == owner)
for _, wide in ipairs({ false, true }) do
  local ranked = wide and new(960, 600, true, 1, 2, { [1] = true }, publicCampaign) or
    new(320, 720, false, 1, 2, { [1] = true }, publicCampaign)
  assert(#stars == 1 and stars[1].color == 0xffe048)
  local records, writes = {}, 0
  ranked.levelResultsHost = {
    ready = function() return true end, flush = function() return true end,
    missing = function(key) return records[key] == nil end,
    read = function(key) return records[key] end,
    write = function(key, value) records[key] = value; writes = writes + 1; return true end,
  }
  local board = progress.ShoveyBoardMark(publicCampaign, 1)
  local key = results.key("shovey.classic", owner, 1)
  assert(results.record(ranked.levelResultsHost, "shovey.classic", owner, 1, board, 51, true))
  paint(ranked)
  local first = assert(target(ranked, 1))
  assert(#stars == 3 and stars[1].x == first.x + 2.5 and stars[1].y == first.y + 52)
  assert(stars[1].width == 17 and stars[3].x - stars[1].x == 34)
  for _, star in ipairs(stars) do assert(star.color == 0xffe048) end
  local saved = assert(records[key])
  for _, bad in ipairs({ (saved:gsub(owner, string.rep("b", 64))), (saved:gsub('"board":%d+', '"board":0')) }) do
    ranked.levelResults, records[key] = nil, bad
    paint(ranked)
    assert(#stars == 1 and stars[1].color == 0xffe048)
  end
  ranked.levelResults, records[key] = nil, nil
  assert(results.record(ranked.levelResultsHost, "shovey.classic", owner, 1, board, 200, true))
  paint(ranked)
  assert(#stars == 3 and stars[1].color == 0xffe048 and stars[2].color == 0x404836 and stars[3].color == 0x404836)
  assert(writes == 2, "rendering and stale records do not write results")
end
local rooms = {
  { 1003, 29, "21-S", "local.secret29a", { -220, 60 }, { -80, -230 }, 119 },
  { 1001, 175, "159-S1", "local.secret175a", { -380, 35 }, { -150, -198 }, 108 },
  { 1002, 175, "159-S2", "local.secret175b", { 140, 290 }, { -545, 166 }, 119 },
}
for _, room in ipairs(rooms) do
  local level, anchor, label, record = room[1], room[2], room[3], room[4]
  for _, wide in ipairs({ false, true }) do
    local x, y = layout.position(anchor, wide, 1)
    local roomX, roomY = layout.secretPosition(level, anchor, wide, 1)
    local offset = room[wide and 6 or 5]
    assert(roomX == x + offset[1] and roomY == y + offset[2])
    local width, height = wide and 1050 or 540, wide and 570 or 930
    local campaign = level == 1003 and publicCampaign or privateCampaign
    discoveries[record] = "0"
    local undiscovered = new(width, height, wide, anchor, 175, nil, campaign)
    assert(not target(undiscovered, level) and not captions["?"])
    discoveries[record] = "1"
    if level ~= 1003 then
      local public = new(width, height, wide, anchor, 175, nil, publicCampaign)
      assert(not target(public, level), "a discovery record cannot add an absent room")
    end
    if campaign then
      local discovered = new(width, height, wide, anchor, 175, nil, campaign)
      local parent = {}
      assert(engine.ShoveyLoad(campaign, parent, anchor))
      parent.moves = 19
      discovered.game = parent
      local node = assert(target(discovered, level), "the discovered room has a detached marker")
      local _, _, artWidth, artHeight = layout.worldBounds(wide, 1)
      local scale = wide and height / artHeight or math.max(0.41, width / artWidth)
      assert(math.abs(node.x + 28 + discovered.mapX - roomX * scale) < 0.001)
      assert(math.abs(node.y + 28 + discovered.mapY - roomY * scale) < 0.001)
      select(discovered, node)
      assert(discovered.mapLevel == level and not discovered.opened and discovered.game == parent)
      paint(discovered)
      assert(captions[locales.text("shovey_level") .. " " .. label] and not captions["★"])
      if wide then
        map.key(discovered, "return")
      else
        discovered.now = discovered.now + 0.2
        select(discovered, assert(target(discovered, level)))
      end
      assert(discovered.opened == "play" and discovered.secretParent == parent and parent.moves == 19)
      assert(discovered.game.level == level and discovered.game.player == room[7])
    end
    discoveries[record] = nil
  end
end
print("World map view: sixteen viewports, pan bounds, double taps, locks, fork rails, reversal, final focus, detached rooms and scoped ratings passed")
os.exit(0)
