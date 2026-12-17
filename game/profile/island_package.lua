local json = require("../puzzle/json")
local unlock = require("./island_unlock")
local sha256 = require("ziran/crypto/sha256").sha256
local http = require("ziran/http/text")
local package = {}
local budget = 64 * 1024 * 1024
local downloadLimit = 16777232

function package.httpTransfer(http)
  local transfer = {}

  function transfer.start(method, url, maxBytes, timeout)
    local request = { url = url, timeout = timeout, maxBytes = maxBytes,
      headers = { { name = "Accept", value = "application/octet-stream" } } }
    local started
    if method == "HEAD" then
      request.method, request.body, request.maxBytes = "HEAD", "", 1
      started = http.start(request)
    else
      started = http.startBytes(request)
    end
    if started.state == "started" then return { id = started.id, head = method == "HEAD", limit = maxBytes } end
  end

  function transfer.poll(request)
    if request.head then
      local result = http.poll(request.id)
      if result.state == "pending" then return end
      if result.state == "done" then return result.status, result.body end
      return false
    end
    if not request.parts then
      local result = http.pollBytes(request.id)
      if result.state == "pending" then return end
      if result.state ~= "bytes" or result.status ~= 200 or result.length ~= request.limit - 1 then return false end
      request.parts = {}
      request.length = 0
    end
    for _ = 1, 8 do
      local result = http.readBytes(request.id)
      if result.state == "pending" then return end
      if result.state ~= "chunk" then return false end
      local bytes = result.bytes
      request.length = request.length + #bytes
      if request.length >= request.limit then return false end
      for at = 1, #bytes, 256 do
        request.parts[#request.parts + 1] = string.char(unpack(bytes, at, math.min(at + 255, #bytes)))
      end
      if result.last then
        if request.length ~= request.limit - 1 then return false end
        return 200, table.concat(request.parts)
      end
    end
  end

  function transfer.stop(request)
    http.cancel(request.id)
  end
  return transfer
end

local transfer = package.httpTransfer(http)

function package.new(host)
  return { host = host, transfer = host.transfer or transfer, owner = "", authorized = false,
    stage = "idle", retained = {}, retainedBytes = 0 }
end

function package.valid(entry)
  return type(entry) == "table" and entry.id == unlock.APP and entry.name == "shovey-island" and
    type(entry.package_id) == "string" and #entry.package_id <= 64 and
    string.match(entry.package_id, "^[a-z0-9][a-z0-9_.-]*$") ~= nil and
    entry.format == "ZX01" and
    unlock.ownerValid(entry.sha256) and type(entry.bytes) == "number" and entry.bytes >= 16 and
    entry.bytes < downloadLimit and entry.bytes == math.floor(entry.bytes)
end

local function word(bytes, offset)
  local a, b, c, d = bytes:byte(offset, offset + 3)
  return a + 256 * (b + 256 * (c + 256 * d))
end

function package.matches(entry, bytes)
  return package.valid(entry) and type(bytes) == "string" and #bytes == entry.bytes and
    string.sub(bytes, 1, 4) == entry.format and word(bytes, 5) == 4 and
    word(bytes, 9) == #bytes and word(bytes, 13) == 0 and sha256(bytes) == entry.sha256
end

local function parsed(text)
  local ok, value = pcall(json.decode, text)
  if ok and type(value) == "table" then return value end
  return {}
end

local function cancel(state)
  if state.request then state.transfer.stop(state.request) end
  state.request, state.cached, state.stage, state.entry = nil, nil, "idle", nil
end

function package.sync(state)
  local included = state.host.included ~= nil
  local answer = parsed(state.host.shop(included and "status" or "shovey.island.grant.status"))
  local owner = unlock.ownerValid(answer.owner) and answer.owner or ""
  if answer.status == "signin" or answer.status == "unowned" then owner = "" end
  local changed = state.owner ~= owner
  if changed or answer.status == "unowned" then
    cancel(state)
    state.owner, state.authorized, state.current = owner, false, nil
  end
  if included then
    state.authorized = owner ~= "" and answer.island_owned == true and (answer.connected == true or state.authorized)
    if not state.authorized then state.stage = "idle" end
  end
  return not changed and owner ~= "", answer
end

function package.path(state, entry)
  if unlock.ownerValid(state.owner) and package.valid(entry) then
    return "island/" .. state.owner .. "/" .. entry.sha256 .. ".zx"
  end
end

local function retain(state, entry, bytes)
  local key = state.owner .. "/" .. entry.sha256
  if not state.retained[key] then
    if state.retainedBytes + #bytes > budget then return false end
    state.retained[key] = bytes
    state.retainedBytes = state.retainedBytes + #bytes
  end
  state.current, state.stage = { digest = entry.sha256, bytes = state.retained[key] }, "ready"
  return true
end

function package.bundle(state, entry)
  package.sync(state)
  if not state.authorized or not package.valid(entry) then return end
  if state.host.included ~= nil then
    if state.includedDigest ~= entry.sha256 or state.includedBytes ~= state.host.included or #state.host.included ~= entry.bytes then
      if not package.matches(entry, state.host.included) then state.stage = "failed"; return end
      state.includedDigest, state.includedBytes = entry.sha256, state.host.included
    end
    state.stage = "ready"
    return state.host.included
  end
  if state.current and state.current.digest == entry.sha256 and #state.current.bytes == entry.bytes then return state.current.bytes end
  if state.stage == "grant" or state.stage == "transfer" then return end
  local bytes = state.host.read(package.path(state, entry))
  if package.matches(entry, bytes) and retain(state, entry, bytes) then return state.current.bytes end
end

local function grantURL(state, entry, answer, now)
  local expires, token = answer.expires_at, answer.grant
  if answer.status ~= "done" or answer.product ~= "shovey.island" or answer.owner ~= state.owner or
    type(expires) ~= "number" or expires ~= math.floor(expires) or expires <= now or expires > now + 3600 or
    type(token) ~= "string" or #token < 88 or #token >= 512 or not string.match(token, "^[A-Za-z0-9_-]+%.[A-Za-z0-9_-]+$") then return end
  return "https://api.waozi.xyz/api/v2/packages/" .. entry.package_id .. "/" .. entry.sha256 .. ".zx/" .. token
end

function package.grantURL(state, entry, text, now)
  if not package.valid(entry) or not unlock.ownerValid(state.owner) then return end
  return grantURL(state, entry, parsed(text), now)
end

local function fail(state)
  cancel(state)
  state.stage = "failed"
end

function package.pump(state)
  local stable, answer = package.sync(state)
  if not stable or state.host.included ~= nil then return end
  local entry = state.entry
  if state.stage == "grant" then
    if answer.status == "pending" then return end
    local url = grantURL(state, entry, answer, state.host.now())
    if not url then fail(state); return end
    local bytes = state.host.read(package.path(state, entry))
    if package.matches(entry, bytes) then state.cached = bytes end
    state.request = state.transfer.start(state.cached and "HEAD" or "GET", url, entry.bytes + 1, 120000)
    if not state.request then fail(state); return end
    state.stage = "transfer"
  end
  if state.stage ~= "transfer" then return end
  local status, body = state.transfer.poll(state.request)
  if status == nil then return end
  local bytes = state.cached or body
  if status ~= 200 or (state.cached and body ~= "") or not package.matches(entry, bytes) or not retain(state, entry, bytes) then
    fail(state)
    return
  end
  if not state.cached then state.host.write(package.path(state, entry), state.current.bytes) end
  state.transfer.stop(state.request)
  state.request, state.cached, state.entry, state.authorized = nil, nil, nil, true
end

function package.fetch(state, entry)
  if not package.valid(entry) then return false end
  if package.bundle(state, entry) then return true end
  if state.host.included ~= nil or state.owner == "" then return false end
  if state.stage == "grant" or state.stage == "transfer" then return true end
  state.entry, state.stage = entry, "grant"
  state.host.shop("shovey.island.grant")
  package.pump(state)
  return state.stage ~= "failed"
end

function package.close(state)
  cancel(state)
  state.authorized, state.owner, state.current, state.retained, state.retainedBytes = false, "", nil, {}, 0
  state.includedDigest, state.includedBytes = nil, nil
end

return package
