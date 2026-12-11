local json = require("../puzzle/json")
local chest = require("./daily_chest")
local locales = require("../i18n/locales")
local reminder = {}
local id = '"hosted:arcade.shovey:shovey.daily-chest"'

local function quote(value)
  return '"' .. string.gsub(value, '[%z\1-\31\\"]', function(char)
    if char == '"' or char == "\\" then return "\\" .. char end
    return string.format("\\u%04x", string.byte(char))
  end) .. '"'
end

local function call(state, request)
  local raw = state.service(request)
  if type(raw) ~= "string" then return nil end
  local ok, reply = pcall(json.decode, raw)
  return ok and type(reply) == "table" and reply.state or nil
end

function reminder.new(service)
  return { service = service }
end

function reminder.active(state, focused, page)
  return state and state.service and focused and page ~= "profile" and page ~= "island"
end

function reminder.policy(enabled, time)
  local hour, minute
  if time then hour, minute = string.match(time, "^(%d%d):(%d%d)$") end
  hour, minute = tonumber(hour), tonumber(minute)
  if not hour or hour > 23 or minute > 59 then hour, minute = 19, 0 end
  return enabled ~= "off", hour, minute
end

function reminder.pump(state, now)
  if not state.service or now < 0 or state.checkedAt == now then return end
  state.checkedAt = now
  local read, write = love.filesystem.read, love.filesystem.write
  local enabled, hour, minute = reminder.policy(read("chest.reminder.enabled"), read("chest.reminder.time"))
  local availableAfter = chest.availableAfter()
  if not enabled or availableAfter < 0 then
    if not state.cancelled then
      state.cancelled = call(state, '{"op":"daily-cancel","id":' .. id .. '}') == "cancelled"
    end
    state.configured = nil
    return
  end
  state.cancelled = nil
  if not state.permissionChecked then
    state.permissionChecked = true
    local status = call(state, '{"op":"daily-status"}')
    if status == "unavailable" and not read("chest.reminder.permission") and
      write("chest.reminder.permission", "asked") and love.filesystem.flush() then
      call(state, '{"op":"daily-authorize"}')
    end
  end
  local key = string.format("%02d:%02d:%d:%s", hour, minute, availableAfter, locales.code())
  if key ~= state.configured then
    state.configured = nil
    local request = string.format('{"op":"daily","id":%s,"hour":%d,"minute":%d,"availableAfter":%d,' ..
      '"suppressOnOpen":true,"suppressWhenFocused":true,"opened":true,"title":%s,"text":%s}', id, hour, minute,
      availableAfter, quote(locales.text("shovey_shop_chest")), quote(locales.text("shovey_chest_reminder")))
    if call(state, request) == "scheduled" then state.configured = key end
  end
  call(state, '{"op":"daily-opened","id":' .. id .. '}')
end

return reminder
