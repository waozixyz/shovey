-- Emit the same completion bodies the player submits, without contacting a node.
local fixture = require("./completion_path_fixture")
local campaign = require("./test_support").campaign()
local host = fixture.new()
host.submit = function(body)
  print(body)
  return '{"status":"done"}'
end
for level = 1, campaign.count do
  local path, game = fixture.win(host, level, campaign.boards[level], campaign.solutions[level])
  assert(path.complete and path:submit(game) == 1, "Missing evidence for level " .. level)
end
