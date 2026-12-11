local json = require("../puzzle/json")
local live = require("../puzzle/live_campaign")
local updates = {}
local preference = "level-updates"

function updates.new(shipped, read, write, service, flush)
  local choice = read(preference)
  local state = { live = live.new(shipped), read = read, write = write, service = service,
    enabled = choice == "on", choice = choice, fetchAt = 0, flush = flush }
  live.restore(state.live, read)
  state.campaign = state.live.campaign
  return state
end

function updates.set(state, enabled)
  local choice = enabled and "on" or "off"
  if state.choice == choice then return true end
  if not state.write(preference, choice) or not state.flush() then return false end
  state.enabled, state.choice, state.fetchAt = enabled, choice, 0
  state.requested, state.done, state.mark, state.compact = nil, nil, nil, nil
  state.live.pending, state.live.campaign = nil, state.campaign
  return true
end

local function decode(text)
  if type(text) ~= "string" or #text > 3 * 1024 * 1024 then return end
  local ok, reply = pcall(json.decode, text)
  if ok and type(reply) == "table" then return reply end
end

function updates.pump(state, now)
  if not state.enabled then return end
  if state.compact then
    if now < state.fetchAt then return end
    if not live.persist(state.live, state.compact, state.mark, state.read, state.write) or not state.flush() then
      state.fetchAt = now + 5
      return
    end
    state.compact, state.campaign = nil, state.live.campaign
    return state.campaign
  end
  if state.live.pending then
    local status, compact = live.step(state.live, 40)
    if status == 1 then state.compact, state.fetchAt = compact, now end
    return
  end
  if state.done or now < state.fetchAt then return end
  state.fetchAt = now + 0.5
  local reply = decode(state.service(state.requested and "status" or live.ID))
  state.requested = true
  if reply and reply.status == "pending" and reply.id == live.ID then return end
  state.done = true
  if not reply or reply.id ~= live.ID or reply.status ~= "done" or type(reply.body) ~= "string" then return end
  local ok, raw = pcall(json.fieldText, reply.body, "document")
  if not ok or not raw then return end
  state.mark = live.mark(raw)
  if not live.checked(state.live, state.mark, state.read) then live.begin(state.live, raw) end
end

return updates
