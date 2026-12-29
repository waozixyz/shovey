local json = require("../puzzle/json")
local results = require("./level_results")
local shared = require("./shared_progress")
local best = { GAME = "shovey.classic", WAIT = 15 }

local function call(session, request)
  local ok, reply = pcall(json.decode, session.host.service(request))
  if ok and type(reply) == "table" then return reply end
  return {}
end

local function text(moves)
  local entries = {}
  for key, count in pairs(moves) do entries[#entries + 1] = string.format('"%s":%d', key, count) end
  return '{"game":"' .. best.GAME .. '","best":{' .. table.concat(entries, ",") .. '}}'
end

local function better(own, known)
  for key, moves in pairs(own) do
    if not known[key] or moves < known[key] then return true end
  end
  return false
end

-- Keeps the fewest moves of every level the same here and in the account. Only
-- after signing in, a won level or news from the account is there anything to do.
function best.pump(view, playing)
  local session = view.progressSession
  if playing or not session.bound or not session.available or session.owner == "" then return end
  local state = view.bestMoves
  if not state or state.owner ~= session.owner then
    state = { owner = session.owner, wait = 0 }
    view.bestMoves = state
  end
  if view.now < state.wait then return end
  local deferred = view.scoresChecked == session.owner and view.scoresDeferred
  local completed = session.record.completed
  local newLevels = state.completed ~= completed
  if newLevels then
    local own = results.give(view, session.owner, state)
    if not own then
      state.done, state.wait = false, view.now + best.WAIT
      return
    end
    state.own, state.completed = own, completed
  end
  if deferred and (state.deferred ~= deferred or newLevels) then
    if results.mergeDeferred(state.own, deferred, completed) then state.done = false end
    state.deferred = deferred
  end
  if state.done and state.revision == session.revision and state.campaign == view.campaign then return end

  local reply = call(session, '{"operation":"get","kind":"game-best","game":"' .. best.GAME .. '"}')
  local document = reply.status == "done" and reply.document
  if type(document) ~= "table" or type(document.best) ~= "table" then
    state.wait = view.now + best.WAIT
    return
  end
  if not shared.confirmOwner(session, view.now) then return end
  if better(state.own, document.best) then
    reply = call(session, '{"operation":"put","kind":"game-best","schema":"entity.game-best.v1","document":' ..
      text(state.own) .. '}')
    if reply.status ~= "done" then
      state.done, state.wait = false, view.now + (reply.status == "pending" and 1 or best.WAIT)
      return
    end
    if not shared.confirmOwner(session, view.now) then return end
    document = reply.document
    if type(document) ~= "table" or type(document.best) ~= "table" then
      state.done, state.wait = false, view.now + best.WAIT
      return
    end
  end
  -- The account has this device's results now, so an older map's can be replaced.
  if state.taken ~= document.updated_at or state.campaign ~= view.campaign then
    local taken, retry = results.take(view, session.owner, document.best)
    if taken and view.achievements then view.achievements.dirty = true end
    state.retry = retry
    if retry then
      state.done, state.wait = false, view.now + best.WAIT
      return
    end
    state.taken = document.updated_at
  end
  state.campaign, state.revision, state.done = view.campaign, session.revision, true
end

return best
