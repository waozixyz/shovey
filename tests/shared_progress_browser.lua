local account = require("../game/profile/account")
local records = require("../game/profile/local_records")
local shared = require("../game/profile/shared_progress")
local json = require("../game/puzzle/json")
local GAME = "shovey.classic"
local owner, writes, reads = string.rep("a", 64), 0, 0
local remote, offline = shared.empty(GAME), false
local staged
remote.unlocked = 4

local function service(text)
  local request = json.decode(text)
  if request.operation == "status" then
    return '{"status":"done","game_progress":"account-v1","account":"' .. owner .. '","sync":"synced"}'
  elseif request.operation == "get" then
    if offline then return '{"status":"pending"}' end
    reads = reads + 1
    return '{"status":"done","document":' .. shared.text(remote) .. '}'
  elseif request.operation == "put" then
    assert(not offline and reads > 0 and shared.valid(request.document, GAME), "hydrate before upload")
    remote, writes = request.document, writes + 1
    return '{"status":"done"}'
  end
  error("unexpected account operation")
end

local function run()
  love.filesystem.setIdentity("shovey-shared-progress-browser-test")
  account.install({ records = service })
  local host = records.host()
  assert(host.ready(), "IDBFS must finish loading")
  local name = shared.name(owner, GAME)
  local prior = host.read(name)
  local session = shared.new(GAME, host)
  if not prior then
    assert(host.missing(), "missing only after hydration")
    offline = true
    shared.pump(session, 0, false)
    assert(session.bound and not session.hydrated and writes == 0)
    assert(shared.save(session, 2, true) and session.durable and session.dirty and writes == 0)
    staged = session
    return
  end

  local saved = json.decode(prior)
  assert(saved.earned.completed == "01", "the failed completion did not survive reload")
  if saved.pending then
    offline = true
    shared.pump(session, 0, false)
    assert(session.bound and session.dirty and session.durable and writes == 0)
    offline = false
    shared.pump(session, 1, false)
    shared.pump(session, 2, false)
    assert(session.bound and not session.dirty and session.durable and writes == 1 and remote.unlocked == 4)
    local acknowledged = json.decode(host.read(name))
    assert(not acknowledged.pending and acknowledged.earned.completed == "01")
    owner = string.rep("b", 64)
    remote = shared.empty(GAME)
    remote.unlocked = 4
    assert(shared.pump(session, 4, false) == 2)
    shared.pump(session, 5, false)
    assert(session.owner == owner and session.record.completed == "" and session.record.unlocked == 4)
    return "recovered"
  end
  assert(host.flush() and saved.earned.unlocked == 4 and writes == 0)
  return "acknowledged"
end

local function report(ok, phase)
  if not ok or phase then
    print((ok and "Shovey browser progress passed " or "Shovey browser progress failed ") .. tostring(phase))
  end
end

function love.load()
  report(pcall(run))
end

function love.update()
  if not staged then return end
  local session = staged
  staged = nil
  report(pcall(function()
    assert(not shared.save(session, 3, true) and not session.durable and writes == 0,
      "an IndexedDB write failure suppresses durable acknowledgement and upload")
    local retry = shared.new(GAME, session.host)
    shared.pump(retry, 1, false)
    assert(not retry.bound and writes == 0, "staged writes cannot become a durable bind")
    return "initial"
  end))
end
