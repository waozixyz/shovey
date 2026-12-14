local account = require("../profile/account")
local storage = require("./storage")
local history = {}
local KEEP, BATCH = 200, 100

-- Each row is a device's observation of this account. The opening balance
-- isn't a reward, and neither the log nor its acknowledgements change coins.
local function append(log, time, cause, chest, levels, spent, bought, carried)
  local last = log.last
  carried = carried or 0
  local balance = math.max(0, chest + levels + bought + carried - spent)
  if not last then cause = "opening"
  elseif carried ~= last.carried then cause = "legacy-balance"
  elseif cause == "play" then
    local changes = {}
    if chest ~= last.chest then changes[#changes + 1] = "daily-chest" end
    if levels ~= last.levels then changes[#changes + 1] = "level" end
    if spent ~= last.spent then changes[#changes + 1] = "shop" end
    if bought ~= last.bought then changes[#changes + 1] = "dew-purchase" end
    if #changes > 0 then cause = table.concat(changes, "-") end
  end
  local amount = last and balance - last.balance or 0
  log.rows[#log.rows + 1] = string.format("%d %s %d %d chest=%d levels=%d spent=%d bought=%d",
    time, cause, amount, balance, chest, levels, spent, bought)
  if carried > 0 then log.rows[#log.rows] = log.rows[#log.rows] .. " carried=" .. carried end
  log.last = { chest = chest, levels = levels, spent = spent, bought = bought, balance = balance, carried = carried }
  log.dirty = true
end

local function load(owner)
  local suffix = owner == "" and "guest" or owner
  local log = { owner = owner, name = "coins.history.v2." .. suffix, rows = {}, first = 1, sent = 0, retry = 0 }
  local text, missing = storage.read(log.name)
  if missing then
    local old, empty = storage.read("coins.history.v1." .. suffix)
    if not old and not empty then return end
    log.id = account.gameCoins("new")
    if not string.match(log.id, "^[0-9a-f]+$") or #log.id ~= 32 then return end
    -- Earlier histories recorded earned and spent coins but no Dew receipts.
    for line in string.gmatch(old or "", "[^\n]+") do
      local time, cause, chest, levels = string.match(line, "^(%d+) (%w+) chest=(%d+) levels=(%d+)")
      local spent = string.match(line, " spent=(%d+)$")
      if time and spent then
        local carried = tonumber(string.match(line, " carried=(%d+)")) or 0
        append(log, tonumber(time), cause, tonumber(chest), tonumber(levels), tonumber(spent), 0, carried)
      end
    end
    return log
  end
  if not text then return end
  local id, first, sent = string.match(text, "^([0-9a-f]+) (%d+) (%d+)\n")
  if not id or #id ~= 32 then return end
  log.id, log.first, log.sent = id, tonumber(first), tonumber(sent)
  for row in string.gmatch(text, "\n([^\n]+)") do log.rows[#log.rows + 1] = row end
  local balance, chest, levels, spent, bought = string.match(log.rows[#log.rows] or "",
    " (%d+) chest=(%d+) levels=(%d+) spent=(%d+) bought=(%d+)$")
  if not balance then return end
  log.last = { chest = tonumber(chest), levels = tonumber(levels), spent = tonumber(spent),
    bought = tonumber(bought), balance = tonumber(balance), carried = 0 }
  return log
end

local function save(log, localOnly)
  -- Trim acknowledged rows only. An offline player may have more than KEEP
  -- changes to send. The sequence number stays stable across trims and retries.
  while #log.rows > KEEP and (localOnly or log.first <= log.sent) do
    table.remove(log.rows, 1)
    log.first = log.first + 1
  end
  local header = string.format("%s %d %d\n", log.id, log.first, log.sent)
  log.dirty = not storage.write(log.name, header .. table.concat(log.rows, "\n") .. "\n")
  return not log.dirty
end

local function send(log, now)
  if now < log.retry then return end
  if not log.batch then
    local events = {}
    for index = math.max(1, log.sent - log.first + 2), #log.rows do
      local time, reason, amount, balance = string.match(log.rows[index], "^(%d+) ([%w%-]+) (%-?%d+) (%d+) ")
      if not time then return end
      log.through = log.first + index - 1
      events[#events + 1] = string.format(
        '{"id":"%s.%08d","occurred_at":%s,"reason":"%s","amount":%s,"balance":%s}',
        log.id, log.through, time, reason, amount, balance)
      if #events == BATCH then break end
    end
    if #events == 0 then return end
    log.batch = '{"owner":"' .. log.owner .. '","events":[' .. table.concat(events, ",") .. ']}'
  end
  local status = account.gameCoins(log.batch)
  if status == "done" then
    log.sent, log.batch = log.through, nil
    save(log, false)
  elseif status ~= "pending" then
    log.retry = now + 30
  end
end

function history.note(state, now, owner, cause, chest, levels, spent, bought)
  if not state.log or state.log.owner ~= owner then state.log = load(owner) end
  local log = state.log
  if not log then return end
  local last = log.last
  -- A pending ledger read doesn't mean the player lost their purchases.
  bought = bought or (last and last.bought) or 0
  if not last or last.carried > 0 or last.chest ~= chest or last.levels ~= levels or
      last.spent ~= spent or last.bought ~= bought then
    append(log, os.time(), cause, chest, levels, spent, bought)
  end
  local localOnly = owner == "" or account.temporary()
  if log.dirty and not save(log, localOnly) then return end
  if not localOnly then send(log, now) end
end

return history
