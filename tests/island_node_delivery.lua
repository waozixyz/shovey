-- Shovey Island ownership and authorized package delivery against a private
-- Mesh node. Run only through tests/island_node_delivery.sh inside waozi/grants'
-- tests/private_node.py, which owns the network namespace, the node, its
-- dummy accounts and Dew, and stages the Island image below. Shovey's own
-- Island clients run against Entity's real Dew service and HTTP transfer.
local entity = require("waozi/entity/hosted")
local grants = require("waozi/grants/grants")
local seed = require("./island_node_seed.ts")
local unlockClient = require("../game/profile/island_unlock")
local packageClient = require("../game/profile/island_package")

local origin, admin = "http://127.0.0.1:18080", "grants-private-node-admin"
-- The ZX01 fixture tests/private_node.py publishes as xyz.waozi.shovey-island.
local image = "ZX01\1\0\0\0\100\0\0\0\0\0\0\0" .. "grants private node island fixture" .. string.rep(".", 50)
local entry = { id = unlockClient.APP, name = "shovey-island", package_id = "xyz.waozi.shovey-island",
  format = "ZX01", sha256 = require("ziran/crypto/sha256").sha256(image), bytes = #image }
assert(#image == 100 and packageClient.valid(entry), "Island fixture descriptor")

local function pass(text) print("PASS " .. text) end
local function pump(label, done, seconds)
  local deadline = os.time() + (seconds or 60)
  while os.time() <= deadline do
    entity.pumpAccounts()
    if done() then return end
  end
  error("timed out: " .. label)
end

local owner = seed.seedAccount(origin)
assert(grants.ownerValid(owner), "seeded account")

-- The Dew service signs in on the private node and reports this owner.
pump("sign-in", function()
  local status = grants.islandStatus(entity.gameShop("status"))
  return status and status.owner == owner and status.connected
end)
pass("Entity signs the new account in on the private node")

-- Shovey's unlock client, driven as island_guest.lua drives it.
local unlock = unlockClient.new()
local files = {}
local package = packageClient.new({ shop = entity.gameShop, now = os.time,
  read = function(path) return files[path] end,
  write = function(path, bytes) files[path] = bytes; return true end })
local function frame()
  local now = os.time()
  local request = unlockClient.next(unlock, now)
  unlockClient.answer(unlock, entity.gameShop(request ~= "" and request or "status"), now)
end

-- Ownership before buying: the node's quote arrives and Island is not owned.
pump("quote", function() frame(); return unlock.price > 0 end)
assert(not unlock.owned and unlock.price == 85000000, "a new account sees the quote and does not own Island")
pass("a new account does not own Island and sees the node's 85 Dew quote")

-- Insufficient funds: buying without Dew offers Buy Dew.
unlockClient.press(unlock, os.time())
pump("insufficient", function() frame(); return unlock.notice == "shovey_island_insufficient" end)
assert(unlockClient.takeAction(unlock) == "dew" and not unlock.owned, "Buy Dew is offered")
pass("buying without Dew reports insufficient Dew and offers Buy Dew")

-- Purchase at the quoted price with dummy Dew.
assert(seed.creditDew(origin, admin, owner, 200000000), "dummy Dew")
unlock.noticeUntil = 0
unlockClient.press(unlock, os.time())
pump("purchase", function() frame(); return unlock.owned end)
assert(unlockClient.record(unlock) == '{"version":1,"owner":"' .. owner .. '","owned":true}', "offline memory record")
pass("buying at the quoted price with 200 dummy Dew makes the node report Island owned")

-- Authorized delivery: grant, download from the issuing node, pin check, cache.
package = packageClient.new(package.host)
local transfer, polled = package.transfer, "no transfer"
package.transfer = { stop = transfer.stop, start = function(method, url, ...)
  local request = transfer.start(method, url, ...)
  polled = method .. " " .. tostring(url):gsub("/[^/]*$", "/<grant>") .. (request and " started" or " refused")
  return request
end, poll = function(request)
  local status, body = transfer.poll(request)
  if status ~= nil then polled = "HTTP " .. tostring(status) .. ", " .. #(body or "") .. " bytes" end
  return status, body
end }
pump("authorized", function() packageClient.sync(package); return package.owner == owner end)
assert(packageClient.fetch(package, entry), "fetch starts")
pump("delivery", function()
  packageClient.pump(package)
  if package.stage == "failed" then
    local answer = entity.gameShop("shovey.island.grant.status") or ""
    error("Island delivery failed (" .. polled .. "); grant status: " .. answer:gsub('"grant":"([^"]?[^"]?[^"]?[^"]?[^"]?[^"]?)[^"]*"', '"grant":"%1…"'))
  end
  return packageClient.bundle(package, entry) == image
end)
assert(files["island/" .. owner .. "/" .. entry.sha256 .. ".zx"] == image, "cached as island/<owner>/<sha256>.zx")
pass("the Island package downloads with the node's grant, matches its pin and is cached")

-- Pack hash mismatch: the same node bytes against another pin are refused.
local wrong = { id = entry.id, name = entry.name, package_id = entry.package_id, format = "ZX01",
  sha256 = string.rep("0", 64), bytes = entry.bytes }
assert(not packageClient.matches(wrong, image), "bytes that do not match the pin")
-- Wrong owner: the grant answer names this owner only.
local answer = entity.gameShop("shovey.island.grant.status")
assert(grants.islandGrant(answer, owner, os.time()) ~= nil, "the reported grant is usable for its owner")
assert(grants.islandGrant(answer, string.rep("a", 64), os.time()) == nil, "not for another owner")
pass("a package that does not match its pin and a grant for another owner are refused")
print("PASS Island ownership and authorized delivery against the private node")
