local fixture = require("./completion_path_fixture")
local paths = require("../game/play/completion_path")
local store = require("./shop_storage_fixture").new()
local host = fixture.new()
local first, other = store.a, store.b
host.status = "pending"
local path, game = fixture.win(host, 1, fixture.map(), "22", first)
assert(path:submit(game) == 1 and not path.submitted, "pending is not a durable receipt")
assert(path:save(game))
local restored = paths.new(host)
assert(restored:restore(game) and not restored.submitted)
local pending = require("../game/profile/pending_wins")
local state = {}
host.defer = function(owner, request) return pending.add(state, owner, request) end
store.writable = false
assert(restored:retry(game, other, 0) == nil and host.calls == 1)
assert(restored:retry(game, first, 0) == false and not restored.submitted)
store.writable = true
assert(restored:retry(game, first, 0.5) == nil)
assert(restored:retry(game, first, 1) and store.flushes == 1)
local nextPath, nextGame = fixture.win(host, 2, fixture.map(), "22", first)
nextPath.actions = string.rep("2", paths.ACTIONS)
assert(nextPath:submit(nextGame) == 1 and nextPath.submitted and nextPath:save(nextGame))
store:reload()
state = {}
local calls = host.calls
for _, owner in ipairs({other, ""}) do pending.pump(state, owner, 2, host.submit) end
assert(host.calls == calls)
host.status = "unavailable"
pending.pump(state, first, 2, host.submit)
assert(host.calls == calls + 1 and host.submitted.level == 1)
host.status = "pending"
pending.pump(state, first, 2.5, host.submit)
assert(host.calls == calls + 1)
pending.pump(state, first, 3, host.submit)
assert(host.calls == calls + 2 and host.submitted.expected_owner == first)
host.status = "done"
pending.pump(state, first, 4, host.submit)
pending.pump(state, first, 4, host.submit)
assert(host.calls == calls + 4 and host.submitted.level == 2 and host.submitted.actions == nextPath.actions)
for name in pairs(store.durable) do assert(name == "language", name) end
local read = love.filesystem.read
love.filesystem.read = function() error("idle read") end
for i = 1, 100 do pending.pump(state, first, 4 + i, host.submit) end
love.filesystem.read = read
local guest, win = fixture.win(host, 3, fixture.map(), "22", "")
host.status, store.flushable = "pending", false
assert(guest:submit(win) == 1 and not guest.submitted)
store:reload()
store.flushable = true
assert(guest:retry(win, "", 105))
store:reload()
state, calls, host.status = {}, host.calls, "done"
pending.pump(state, first, 106, host.submit)
assert(host.calls == calls)
pending.pump(state, "", 107, host.submit)
assert(host.calls == calls + 1 and host.submitted.expected_owner == "")
local again, level = fixture.win(host, 4, fixture.map(), "22", first)
host.status, store.flushable = "pending", false
assert(again:submit(level) == 1 and not again.submitted)
local writes = store.writes
store.flushable = true
assert(again:retry(level, first, 110) and store.writes == writes)
store:reload()
state, calls, host.status = {}, host.calls, "done"
pending.pump(state, first, 111, host.submit)
pending.pump(state, first, 112, host.submit)
assert(host.calls == calls + 1 and host.submitted.level == 4)
print("Pending wins survive Next and restart, respect owner and idle without reads")
os.exit(0)
