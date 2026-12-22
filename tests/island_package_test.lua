local island = require("../game/profile/island_package")
local sha256 = require("ziran/crypto/sha256").sha256
local alice, bob = string.rep("a", 64), string.rep("b", 64)
local function header(size)
  return "ZX01" .. string.char(1, 0, 0, 0, size % 256, math.floor(size / 256), 0, 0, 0, 0, 0, 0)
end
-- Like a real image, the body is not text: Lua hands valid UTF-8 to other
-- languages as text and everything else as bytes.
local body = "fixture-owned-island" .. string.char(255, 0)
local payload = header(16 + #body) .. body
local token = string.rep("a", 44) .. "." .. string.rep("b", 86)
local now = 2000000000
local entry = { id = "arcade.shovey-island", name = "shovey-island", package_id = "fixture.shovey.island",
  format = "ZX01", sha256 = sha256(payload), bytes = #payload }
local owner, grantStatus, product, grantOwner = "", "idle", "shovey.island", nil
local origin = "https://api.waozi.xyz"
local expiry = now + 3600
local starts, grants, stops, status = 0, 0, 0, 200
local pending, corrupt, bundledOwned, connected = false, false, false, true
local head, url, files = nil, nil, {}
local host = { transfer = {} }

function host.shop(request)
  if request == "status" then
    return string.format('{"owner":"%s","status":"idle","island_owned":%s,"connected":%s}',
      owner, tostring(bundledOwned), tostring(connected))
  end
  if request == "shovey.island.grant" then
    grants = grants + 1
    if grantStatus == "idle" then grantStatus = "done" end
  end
  return string.format('{"product":"%s","owner":"%s","status":"%s","grant":"%s","expires_at":%d,"origin":"%s"}',
    product, grantOwner or owner, grantStatus, token, expiry, origin)
end
function host.read(path) return files[path] end
function host.write(path, bytes) files[path] = bytes; return true end
function host.now() return now end
function host.transfer.start(method, route, limit, timeout)
  assert((method == "GET" or method == "HEAD") and limit == #payload + 1 and timeout == 120000)
  starts, head, url = starts + 1, method == "HEAD", route
  return { head = head }
end
function host.transfer.poll(request)
  if pending then return end
  return status, request.head and "" or (corrupt and string.rep("X", #payload) or payload)
end
function host.transfer.stop(request)
  assert(request and not request.stopped)
  request.stopped = true
  stops = stops + 1
end

local client = island.new(host)
assert(not island.fetch(client, entry) and starts == 0, "guest cannot transfer")
owner, grantStatus = alice, "unowned"
assert(not island.fetch(client, entry) and starts == 0, "unowned cannot transfer")
grantStatus = "idle"
assert(island.fetch(client, entry) and island.bundle(client, entry) == payload and starts == 1 and grants == 1)
assert(url == "https://api.waozi.xyz/api/v2/packages/fixture.shovey.island/" .. entry.sha256 .. ".zx/" .. token, "protected grant route")
island.close(client)
client = island.new(host)
grantStatus = "failed"
assert(not island.bundle(client, entry) and starts == 1, "cold offline cache needs authority")
grantStatus = "done"
assert(island.fetch(client, entry) and starts == 2 and head, "verified cache reopens through HEAD")
grantStatus = "failed"
assert(island.bundle(client, entry) == payload, "authorized account keeps offline access")
owner = bob
island.sync(client)
files[island.path(client, entry)] = payload
assert(not island.bundle(client, entry), "account switch invalidates authorization")
grantStatus, grantOwner = "done", alice
assert(not island.grantURL(client, entry, host.shop("shovey.island.grant.status"), now) and starts == 2, "grant owner binding")
origin = "http://127.0.0.1:8080"
assert(island.grantURL(client, entry, host.shop("shovey.island.grant.status"), now) == nil, "grant owner binding at any node")
grantOwner = nil
assert(island.grantURL(client, entry, host.shop("shovey.island.grant.status"), now) ==
  "http://127.0.0.1:8080/api/v2/packages/fixture.shovey.island/" .. entry.sha256 .. ".zx/" .. token, "grant opens only its own node")
origin = ""
assert(not island.fetch(client, entry) and starts == 2, "grant without its node")
origin = "http://node.example"
assert(not island.fetch(client, entry) and starts == 2, "grant from a plain-http node")
origin = "https://api.waozi.xyz"
product = "another.product"
assert(not island.fetch(client, entry) and starts == 2, "wrong product")
product, expiry = "shovey.island", now - 1
assert(not island.fetch(client, entry) and starts == 2, "expired grant")
expiry, status = now + 3600, 403
assert(not island.fetch(client, entry) and not island.bundle(client, entry) and client.stage == "failed", "node signature refusal")
status, corrupt = 200, true
files[island.path(client, entry)] = "tampered"
assert(not island.fetch(client, entry) and not island.bundle(client, entry), "digest rejects corrupt transfer")
corrupt, pending = false, true
assert(island.fetch(client, entry) and client.stage == "transfer")
owner = ""
local stopsBeforeLogout = stops
island.pump(client)
assert(client.stage == "idle" and not client.request and stops == stopsBeforeLogout + 1 and not island.bundle(client, entry), "logout cancels in-flight transfer")
owner, pending = bob, false
assert(island.fetch(client, entry) and island.bundle(client, entry) == payload, "retry after logout")
grantStatus = "unowned"
assert(not island.bundle(client, entry), "explicit revocation")
owner, grantStatus = alice, "done"
island.sync(client)
local path = island.path(client, entry)
files[path] = "tampered"
assert(island.fetch(client, entry) and not head and island.matches(entry, files[path]), "redownload writes retained bytes")
for _ = 1, 9 do
  owner = ""
  island.pump(client)
  owner = alice
  assert(island.fetch(client, entry) and island.bundle(client, entry) == payload)
end
assert(client.retainedBytes <= #payload * 2, "bounded retention across account cycles")
island.close(client)

host.included = payload
client = island.new(host)
local transfersBefore, grantsBefore = starts, grants
assert(not island.fetch(client, entry) and not island.bundle(client, entry), "bundled bytes convey no ownership")
bundledOwned, connected = true, false
assert(not island.fetch(client, entry), "cold included content needs connected ownership")
connected = true
assert(island.fetch(client, entry) and island.bundle(client, entry) == payload)
connected = false
assert(island.bundle(client, entry) == payload, "included content remains available offline for same owner")
owner = bob
assert(not island.bundle(client, entry))
connected = true
assert(island.fetch(client, entry))
bundledOwned = false
assert(not island.bundle(client, entry), "included access is revoked")
bundledOwned, owner = true, ""
assert(not island.bundle(client, entry), "included access ends on logout")
owner, host.included = alice, header(#payload) .. string.rep("x", #body)
assert(not island.fetch(client, entry), "bundled content still requires exact digest")
assert(starts == transfersBefore and grants == grantsBefore, "bundled distribution uses no grant or transfer")
island.close(client)

-- Exercise the production HTTP adapter with the provider's real reply shape.
local bytes = {}
for at = 1, 518 do bytes[at] = (at - 1) % 256 end
local binary = header(16 + #bytes)
for _, byte in ipairs(bytes) do binary = binary .. string.char(byte) end
local index = 0
local http = {}
http.startBytes = function(request)
  assert(request.url:match("fixture%.shovey%.island") and request.maxBytes == #binary + 1)
  return { state = "started", id = 12 }
end
http.pollBytes = function(id)
  assert(id == 12)
  return { state = "bytes", status = 200, length = #binary }
end
http.readBytes = function(id)
  assert(id == 12)
  index = index + 1
  if index == 1 then
    -- ziran/http hands chunks over as ZX byte arrays.
    return { state = "chunk", bytes = table.array(string.byte(binary, 1, 16)), last = false }
  elseif index == 2 then
    return { state = "pending" }
  end
  assert(index == 3)
  return { state = "chunk", bytes = table.array(unpack(bytes)), last = true }
end
http.cancel = function(id) assert(id == 12) end
local retained
local delivery = island.new({ shop = host.shop, now = host.now, read = function() end,
  write = function(_, data) retained = data; return true end, transfer = island.httpTransfer(http) })
entry.sha256, entry.bytes = sha256(binary), #binary
assert(island.fetch(delivery, entry) and not retained, delivery.stage .. " after " .. index .. " HTTP reads")
island.pump(delivery)
assert(island.bundle(delivery, entry) == binary and retained == binary)
-- Only the ZX01 revisions the Ziran reader accepts are Island images.
local future = "ZX01" .. string.char(4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
future = string.sub(future, 1, 8) .. string.char(20, 0, 0, 0, 0, 0, 0, 0) .. "body"
assert(not island.matches({ id = entry.id, name = entry.name, package_id = entry.package_id, format = "ZX01",
  sha256 = sha256(future), bytes = #future }, future), "unknown ZX01 revision")
print("Island package: protected grant, expiry, digest, retry, cache and bundled account isolation passed")
