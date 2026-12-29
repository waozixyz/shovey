local paths = require("../game/play/completion_path")
local rules = require("../game/puzzle/rules")
local fixture = require("./completion_path_fixture")
local host = fixture.new()
local original = fixture.map()
local path, game = fixture.start(host, 1, original)
assert(path.complete and path.trace == "0d")
for _ = 1, 50 do
  game = fixture.act(path, game, "3"); game = fixture.act(path, game, "1")
  assert(path:save(game) and path:submit(game) == 0)
end
assert(host.calls == 0 and #path.actions == 100 and game.moves == 100)
local packed = host.read("local.path.meta")
assert(paths.decode(packed).format == 2 and host.writes == 50)
local restored = paths.new(host)
-- Old chunked saves remain readable. Invalid packed data must never pick up
-- stale chunks from a previous attempt in the same bank.
local prefix = "local.path." .. path.bank
assert(paths.chunksSave(host, prefix, "a", path.actions) and paths.chunksSave(host, prefix, "t", path.trace))
host.records["local.path.meta"] = path:metadata(game, host.checkpoint(game))
assert(restored:restore(game) and restored.actions == path.actions and restored.trace == path.trace)
host.records["local.path.meta"] = packed:gsub('"route":"', '"route":"1')
assert(not restored:restore(game))
host.records["local.path.meta"] = packed:gsub('"cells":"..', '"cells":"ff')
assert(not restored:restore(game))
host.records["local.path.meta"] = packed
assert(restored:restore(game) and restored.complete and restored.actions == path.actions and restored.trace == path.trace and restored.owner == "first")
game = fixture.act(restored, game, "2"); game = fixture.act(restored, game, "2")
assert(game.won and game.moves == 102 and restored:keepBest(game))
assert(restored:submit(game) == 1 and host.calls == 1 and host.submitted.moves == 102 and host.submitted.evidence_complete and host.submitted.level == 1)
assert(restored:submit(game) == 0 and restored:save(game))
local reopened = paths.new(host)
assert(reopened:restore(game) and reopened.submitted and reopened:submit(game) == 0)
game.won = false
path:start(game, original, "second")
assert(not path.complete and path.trace == "0f" and not path:restore(game))

path, game = fixture.start(host, 2, fixture.map({ { 1, 14, 70 } }))
game = fixture.act(path, game, "2")
assert(game.won and game.moves == 2 and path.actions == "2" and path.trace == "0d0e0f")
path, game = fixture.start(host, 3, fixture.map({ { 0, 14, 73 }, { 0, 50, 73 } }))
game = fixture.act(path, game, "2")
assert(game.player == 50 and path.trace == "0d0e32" and path.actions == "2" and game.moves == 1)
game.ground[51], game.objects[14] = 73, 9
game = fixture.act(path, game, "2")
assert(game.player == 50 and path.trace == "0d0e323332")
game.powers = bit.bor(game.powers, rules.SHOVEY_AMMO)
game = fixture.act(path, game, "f")
assert(path.actions == "22f" and path.trace == "0d0e323332" and game.moves == 3)
game.powers = bit.bor(game.powers, rules.SHOVEY_REVERSE)
game = fixture.act(path, game, "2")
assert(game.player == 49 and path.trace == "0d0e32333231")

local function count(level) return paths.decode(host.read("local.path.best." .. level .. ".index")).count end
fixture.win(host, 4, original, "22")
assert(count(4) == 1)
path, game = fixture.win(host, 4, original, "3131313122")
assert(game.moves == 10 and count(4) == 2 and path:submit(game) == 1 and host.submitted.moves == 10)
path, game = fixture.win(host, 4, original, "313131313122")
assert(count(4) == 2 and path:submit(game) == 1 and host.submitted.moves == 12)
path, game = fixture.win(host, 4, original, "31313131313122", "second")
host.status = "owner-changed"
assert(count(4) == 3 and path:submit(game) == 2 and host.submitted.expected_owner == "second")
path, game = fixture.start(host, 4, original, "second")
game = fixture.act(path, game, "2")
path:start(game, original, "second")
game = fixture.act(path, game, "2")
assert(not path.complete and path:keepBest(game) and count(4) == 3)
host.status = "signin"
assert(path:submit(game) == 1 and not host.submitted.evidence_complete)
fixture.win(host, 4, fixture.map({ { 2, 20, 135 } }), "22")
assert(count(4) == 4)

path, game = fixture.start(host, 5, original)
path.actions = string.rep("2", paths.INLINE - #path.trace)
assert(path:save(game) and paths.decode(host.read("local.path.meta")).format == 2)
assert(path:restore(game))
path.actions = path.actions .. "3"
assert(path:save(game) and paths.decode(host.read("local.path.meta")).format == 1)
assert(path:restore(game) and path.actions:sub(-1) == "3" and path.trace == "0d")
path.actions = string.rep("2", paths.ACTIONS)
path.trace = path.trace .. string.rep("0", paths.TRACE_BYTES - 2)
assert(path:save(game))
restored = paths.new(host)
assert(restored:restore(game) and #restored.actions == paths.ACTIONS and #restored.trace == paths.TRACE_BYTES)
local writes = host.writes
assert(path:save(game) and host.writes == writes + 1)
path:action(game, { game }, "2")
assert(not path.complete and #path.actions == paths.ACTIONS)
host.refuse = true
assert(not path:save(game))
host.refuse = false
assert(restored:restore(game) and restored.complete)
host.records["local.path.0.t.0"], host.records["local.path.1.t.0"] = "ff", "ff"
assert(not restored:restore(game))
local anonymousHost = fixture.new()
path, game = fixture.start(anonymousHost, 6, original)
path:start(game, original, nil)
assert(path.owner == nil and not path.complete and path:save(game))
restored = paths.new(anonymousHost)
assert(restored:restore(game) and restored.owner == nil and not restored.complete)
game = fixture.act(restored, game, "2"); game = fixture.act(restored, game, "2")
assert(game.won and restored:keepBest(game) and restored:submit(game) == 0 and anonymousHost.calls == 0)
assert(anonymousHost.read("local.path.best.6.index") == "")

local levels = require("../game/puzzle/levels")
local verify = require("../game/puzzle/level_replay").ShoveyRulesVerify
local file = assert(io.open("levels/approved.boards", "r"))
local campaign = levels.ReadCampaign(file:read("*a")); file:close()
local campaignHost = fixture.new()
for index = 1, campaign.count + 1 do
  local number = index <= campaign.count and index or levels.CHEST_LEVEL
  local map, route = campaign.boards[number], campaign.solutions[number]
  assert(#map == 1440, "campaign needs its full normalized map")
  path, game = fixture.start(campaignHost, number, map)
  for at = 1, #route do game = fixture.act(path, game, string.sub(route, at, at)) end
  assert(game.won and path.complete and verify(number, map, path.actions, path.trace, game.moves), "campaign evidence failed for " .. number)
end
assert(campaignHost.calls == 0)
print("Local tests: all " .. campaign.count .. " campaign routes and chest produce replayable completion evidence without mid-game service calls")
print("Local tests: completion paths retain checkpoints, slide/portal traces, owner/map bests, qualifying runs, one win submission and bounded chunks")

local disk = fixture.new()
local map = fixture.map()
local diskRead = disk.read
disk.read = function(key) return diskRead(key), not disk.records[key] end
fixture.win(disk, 1, map, "22", "")
fixture.win(disk, 2, map, "22", "temp")
fixture.win(disk, 3, map, "22", "other")
local function transfer(guest)
  return { owner = "signed", previous = "temp", guest = guest, level = 1, slot = 0 }
end
local cursor = transfer(true)
for _, status in ipairs({ "unavailable", "owner-changed", "pending" }) do
  disk.status = status
  assert(not paths.adopt(disk, cursor, 3) and cursor.level == 1 and cursor.slot == 0)
  assert(disk.submitted.expected_owner == "signed" and disk.submitted.actions == "22")
end
disk.status = "done"
assert(paths.adopt(disk, cursor, 3) and disk.calls == 5 and disk.submitted.level == 2)
assert(paths.adopt(disk, transfer(false), 3) and disk.calls == 6 and disk.submitted.level == 2)
assert(paths.decode(disk.read("local.path.best.1.0.meta")).owner == "")
print("Joined routes retry until durable, preserve local evidence and exclude unrelated profiles")

-- Entity rejects malformed evidence permanently. Keep its local record and
-- continue transferring eligible wins, even after an initial pending reply.
local submit = disk.submit
for _, delayed in ipairs({ false, true }) do
  local attempts, accepted = 0, 0
  disk.submit = function(request)
    local proof = paths.decode(request)
    assert(proof.expected_owner == "signed")
    if proof.level == 1 then
      attempts = attempts + 1
      if delayed and attempts == 1 then return '{"status":"pending"}' end
      return '{"status":"rejected"}'
    end
    assert(proof.level == 2)
    accepted = accepted + 1
    return submit(request)
  end
  local scan = transfer(true)
  for t = 0, 3 do if paths.adopt(disk, scan, 3, t) then break end end
  print("Rejected attempts and later accepted wins", attempts, accepted)
  assert(attempts == (delayed and 2 or 1) and accepted == 1)
  assert(paths.decode(diskRead("local.path.best.1.0.meta")).owner == "")
end
disk.submit = submit
local normal = disk.read
for _, suffix in ipairs({ "index", "0.meta", "0.a.0", "0.t.0" }) do
  local scan, refused = transfer(true), 0
  disk.read = function(key)
    if key == "local.path.best.1." .. suffix then refused = refused + 1; return nil, false end
    return normal(key)
  end
  for frame = 0, 119 do assert(not paths.adopt(disk, scan, 3, frame / 60)) end
  print("Refused adoption reads in two seconds", suffix, refused)
  assert(refused == 2)
  disk.read = normal
  local before = disk.calls
  assert(paths.adopt(disk, scan, 3, 2) and disk.calls == before + 2)
end
