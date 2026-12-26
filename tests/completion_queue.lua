local entity = require("waozi/entity/hosted")
local decode = require("../game/play/completion_path").decode
local fixture = require("./completion_path_fixture")
local campaign = require("./test_support").campaign()
local host = fixture.new()
local request
host.submit = function(body)
  request = body
  return '{"status":"pending"}'
end
local path, game = fixture.win(host, 1, campaign.boards[1], campaign.solutions[1], "")
assert(path.complete and path:submit(game) == 1 and request)
entity.temporaryAccounts(false)
local deadline = os.time() + 15
local reply
repeat
  entity.pumpAccounts()
  reply = decode(entity.completions(request))
  assert(os.time() < deadline, "guest completion unavailable")
until reply.status ~= "unavailable"
local initial = reply.status
assert(initial == "pending" or initial == "done", initial)
local changed = request:gsub('"expected_owner":""', '"expected_owner":"' .. string.rep("a", 64) .. '"')
assert(decode(entity.completions(changed)).status == "owner-changed")
while reply.status == "pending" do
  entity.pumpAccounts()
  reply = decode(entity.completions(request))
  assert(os.time() < deadline, "guest proof not durable")
end
assert(reply.status == "done")
print(initial, reply.id)
os.exit(0)
