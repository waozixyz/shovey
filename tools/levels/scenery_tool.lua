-- scenery [--levels DIR] [--no-generate] LEVEL...
local commands = require("./commands")
local data = require("./authoring")
local scenery = require("./scenery")

commands.run("scenery", function(args)
  local options = commands.options(args)
  assert(#options.operands > 0, "usage: scenery [--levels DIR] [--no-generate] LEVEL...")
  local path = options.directory .. "/classic.json"
  local campaign, original = commands.campaign(path)
  local dressed = {}
  for _, operand in ipairs(options.operands) do
    local number = assert(commands.count(operand), "invalid level number")
    local entry = assert(campaign.levels[number], "there is no such level")
    assert(not dressed[number], "level " .. number .. " is named twice")
    local hex, route = data.entry(entry, true)
    local board, tally = scenery.dress(hex, route, number)
    data.put(entry.engine_variant or entry, board, route)
    dressed[number] = true
    print(string.format("level %d: %d moss, %d shore, %d small plants, %d blocking pieces; the route still wins",
      number, tally.moss, tally.shore, tally.small, tally.blocking))
  end
  commands.save(options, path, campaign, original, true)
end)
