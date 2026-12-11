-- shorten [--levels DIR] [--no-generate] [LEVEL...]
-- shorten --route|--describe LEVEL BOARDHEX ROUTE
local commands = require("./commands")
local data = require("./authoring")
local routes = require("./routes")

commands.run("shorten", function(args)
  if args[1] == "--route" or args[1] == "--describe" then
    local level = assert(commands.count(args[2]), "invalid level number")
    assert(#args == 4, "expected LEVEL BOARDHEX ROUTE")
    if args[1] == "--describe" then
      print(routes.describe(args[3], level, args[4]))
    else
      local route = routes.shorten(args[3], level, args[4])
      assert(data.wins(args[3], level, route), "route does not win")
      print(route)
    end
    return
  end
  local options = commands.options(args)
  local path = options.directory .. "/classic.json"
  local campaign, original = commands.campaign(path)
  local selected = {}
  for _, value in ipairs(options.operands) do
    local number = assert(commands.count(value), "invalid level number")
    assert(campaign.levels[number], "there is no such level")
    selected[number] = true
  end
  local changed, saved = 0, 0
  for number, entry in ipairs(campaign.levels) do
    if #options.operands == 0 or selected[number] then
      local raw, route = data.entry(entry, true)
      local shorter = data.validRoute(route) and routes.shorten(raw, number, route)
      if shorter and #shorter < #route then
        if entry.engine_variant then entry = entry.engine_variant end
        entry.solution = shorter
        changed, saved = changed + 1, saved + #route - #shorter
        print(string.format("level %d: %d -> %d moves", number, #route, #shorter))
      end
    end
  end
  if changed == 0 then print("every route is already as short as this finds"); return end
  commands.save(options, path, campaign, original, false)
  print(string.format("%d routes shortened by %d moves in all", changed, saved))
end)
