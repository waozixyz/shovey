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
os.exit(0)
