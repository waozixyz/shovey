local store = require("./shop_storage_fixture").new()
local collectibles = require("../game/shop/collectibles")
local fixture = require("./test_support")
local guest, a, b = "", store.a, store.b

assert(not collectibles.found(1) and collectibles.record(1) == 1)
assert(collectibles.record(1) == 0 and store.writes == 1)
store:reload()
assert(collectibles.read() and collectibles.found(1))
store.ready = false
assert(not collectibles.read() and not collectibles.found(1))
store.ready = true
assert(collectibles.found(1))

store.owner = a
assert(not collectibles.found(1) and collectibles.record(2) == 1)
assert(not collectibles.found(2, b) and collectibles.found(1, guest) and not collectibles.found(2, guest))
store.ready = false
assert(collectibles.record(3, a) == -1)
store.owner, store.ready, store.writable = b, true, false
assert(collectibles.record(3, a) == -1 and not collectibles.found(3))
store.writable, store.flushable = true, false
assert(collectibles.record(3, a) == -1)
store.flushable = true
assert(collectibles.record(3, a) == 1 and collectibles.record(3, a) == 0)
assert(collectibles.found(3, a) and not collectibles.found(3, b))
assert(collectibles.record(1, "invalid-owner") == -1 and collectibles.record(0, a) == 0 and collectibles.record(17, a) == 0)

store.staged["collectibles.v1.guest"] = "invalid"
local writes = store.writes
assert(collectibles.record(2, guest) == -1 and store.writes == writes)
store:reload()
local keys = { "shovey_book", "shovey_book_complete", "shovey_book_hint", "shovey_book_found" }
assert(#collectibles.items == 16)
for index, item in ipairs(collectibles.items) do
  assert(collectibles.available(item[2], b) == index and item.cell >= 0 and item.cell < 240)
  assert(#fixture.read(item.icon) > 0)
  keys[#keys + 1], keys[#keys + 2] = item.name, item.line
  assert(collectibles.record(index, b) == 1 and collectibles.found(index, b))
  assert(not collectibles.available(item[2], b))
end
for _, locale in ipairs({ "cs", "de", "en", "es", "fr", "id", "it", "ja", "ko", "pt", "ru", "zh" }) do
  local text = fixture.read("src/locales/" .. locale .. ".txt")
  for _, key in ipairs(keys) do
    local _, count = text:gsub("%[" .. key .. "%]", "")
    assert(count == 1, locale .. " " .. key)
  end
end

print("Collectibles: record once, durable reload, guest and account isolation, deferred owner, failed storage retries, corrupt records and all 16 items in 12 locales passed")
local play = require("../game/play/shovey_view")
local engine = require("../game/puzzle/engine")
local view = { campaign = fixture.campaign(), page = "play", mini = true, muted = true,
  now = 0, tickAt = 10, rewards = {} }
local function pickup(index)
  local item = collectibles.items[index]
  view.game = {}
  assert(engine.ShoveyLoad(view.campaign, view.game, item[2]))
  view.game.player = item.cell
  play.update(view)
end
store.owner, store.writable = guest, false
pickup(2)
pickup(3)
for i = 1, 120 do play.update(view) end
assert(view.pendingCollectible.next and not view.pendingCollectible.next.next)
store.owner, store.writable = a, true
pickup(4)
play.retryRewards(view)
assert(not view.pendingCollectible)
assert(collectibles.found(2, guest) and collectibles.found(3, guest), "a later guest pickup was lost")
assert(collectibles.found(4, a) and not collectibles.found(4, guest), "pending guest blocked another profile")
print("Both pending pickups recovered for the guest and did not block the new profile")
-- Import the complete book in one durable update, preserving destination-only bits.
local destination = "collectibles.v1." .. a
store.staged[destination] = store.staged[destination]:sub(1, 63) .. "1"
assert(love.filesystem.flush())
local before = store.durable[destination]
store.flushable = false
assert(not collectibles.join(b, a) and store.staged[destination] == before)
store.flushable = true
local writes, flushes = store.writes, store.flushes
assert(collectibles.join(b, a))
print("Book import writes and flushes", store.writes - writes, store.flushes - flushes)
assert(store.writes == writes + 1 and store.flushes <= flushes + 2)
assert(store.durable[destination] == string.rep("1", 16) .. string.rep("0", 47) .. "1")
store:reload()
assert(collectibles.read() and collectibles.found(16, a))
assert(collectibles.join(b, a) and store.writes == writes + 1)
-- A refused primary file must not lose later discoveries on restart.
local name, write = "collectibles.v1.guest", love.filesystem.write
store.owner = guest
love.filesystem.write = function(path, value) return path ~= name and write(path, value) end
pickup(5)
pickup(6)
assert(view.pendingCollectible and store.durable[name .. ".pending"], "guest pickups lacked a durable retry")
view.pendingCollectible = nil
store:reload()
local restarted = { now = 0, achievements = {} }
local read, checks = love.filesystem.read, 0
love.filesystem.read = function(path)
  if path == name .. ".pending" then checks = checks + 1 end
  return read(path)
end
for frame = 0, 119 do
  restarted.now = frame / 60
  collectibles.pump(restarted)
end
assert(checks == 2 and not collectibles.found(5, guest))
love.filesystem.write = write
local remove = love.filesystem.remove
love.filesystem.remove = function() return false end
restarted.now = 2
collectibles.pump(restarted)
assert(restarted.achievements.dirty and collectibles.found(5, guest) and collectibles.found(6, guest))
assert(store.durable[name .. ".pending"] and not collectibles.found(4, guest))
local savedWrites = store.writes
store:reload()
love.filesystem.remove = remove
restarted = { now = 0, achievements = {} }
collectibles.pump(restarted)
assert(not store.durable[name .. ".pending"] and store.writes == savedWrites)
checks = 0
for i = 1, 120 do restarted.now = i / 60; collectibles.pump(restarted) end
assert(checks == 0)
love.filesystem.read = read
print("Two pickups recovered across disk reload, interrupted cleanup, zero subsequent idle checks")
-- On promotion the source can be imported before that owner ever opens the book.
local nextOwner = string.rep("c", 64)
assert(collectibles.defer(7, guest))
store:reload()
store.owner = nextOwner
collectibles.pump(restarted)
assert(not collectibles.found(7) and store.durable[name .. ".pending"])
assert(collectibles.join(guest, nextOwner) and collectibles.found(7) and not collectibles.found(4))
assert(not store.durable[name .. ".pending"])
assert(write(name .. ".pending", "invalid"))
assert(not collectibles.join(guest, nextOwner) and not collectibles.defer(8, guest))
assert(store.staged[name .. ".pending"] == "invalid")
print("Only an explicit guest import recovered the source book, unreadable retries preserved")
local book = require("../game/shop/collectible_book")
local theme = require("../game/ui/shovey_theme")
local frame = require("../game/shop/shop_frame")
local function noop() end
love.graphics = { circle = noop }
frame.garden, frame.board = noop, noop
theme.box, theme.art, theme.color, theme.clip, theme.scrollClip, theme.unclip = noop, noop, noop, noop, noop, noop
theme.font = function() return { getWrap = function() return 10, {"line"} end, getHeight = function() return 15 end } end
local labels = {}
theme.text = function(label) labels[label] = true end
assert(require("../game/i18n/locales").select("en"))
view.width, view.height, view.scroll = 390, 844, 0
store.owner, checks = a, 0
love.filesystem.read = function(path)
  if path == destination then
    checks = checks + 1
    if view.now < 2 then return nil end
  end
  return read(path)
end
for i = 0, 119 do
  view.now, view.targets = i / 60, {}
  book.draw(view)
  assert(#view.targets == 0)
end
assert(checks == 2)
view.now = 2
book.draw(view)
assert(labels["16 / 16"] and #view.targets == 16 and checks == 3)
view.targets[1].action()
assert(view.journalItem == 1)
store.owner, view.targets = string.rep("d", 64), {}
book.draw(view)
assert(not view.journalItem and #view.targets == 0 and labels["0 / 16"])
print("Journal recovered all 16 controls on the third read and cleared selection on profile switch")
os.exit(0)
