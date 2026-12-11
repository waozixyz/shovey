-- Campaign and engine probes on the same runtime and rules as the game.
local rules = require("../../game/puzzle/rules")
local solver = require("../../game/solver/solver")
local catalog = require("../../game/i18n/catalogs").catalog
local data = require("../levels/authoring")
local commands = require("../levels/commands")

local function campaign()
  local file = os.getenv("SHOVEY_BENCH_LEVELS")
  if not file then file = data.read("levels/classic.json") and "levels/classic.json" or "levels/approved.json" end
  local document = commands.campaign(file)
  return document.levels
end

local function board(entries, number)
  return assert(data.entry(entries[number], true), "no board at level " .. number)
end

local function positive(value, default)
  if value == nil then return default end
  local number = tonumber(value)
  assert(number and number % 1 == 0 and number > 0, "expected a positive integer")
  return number
end

local function native(args)
  local entries = campaign()
  local first = positive(args[1], 1)
  local last = math.min(positive(args[2], #entries), #entries)
  local budget = positive(args[3], 40000000)
  local search = args[4]
  local methods = { ["0"] = "greedy", ["1"] = "chain", ["2"] = "bfs", ["3"] = "macro-bfs" }
  search = methods[search] or search
  if search then
    assert(search == "greedy" or search == "chain" or search == "bfs" or search == "macro-bfs", "unknown search")
  end
  assert(first <= last and #args <= 4, "usage: bench [FIRST [LAST [MAX_STATES [SEARCH]]]]")
  local binary = os.getenv("SHOVEY_BENCH_SOLVER") or "build/shovey-solve-classic"
  local won, seconds, states = 0, 0, 0
  for number = first, last do
    local hex = board(entries, number)
    local command = data.quote(binary) .. " solve --level " .. number .. " --max-states " .. budget .. " --max-mb 128"
    if search then command = command .. " --only " .. search end
    local pipe = assert(io.popen(command .. " " .. data.quote(hex) .. " 2>&1", "r"))
    local output = pipe:read("*a")
    pipe:close()
    local stats = data.decode(string.match(output, "stats (%b{})"))
    assert(stats, "solver could not benchmark level " .. number .. "\n" .. output)
    if stats.solved then
      local route = string.match("\n" .. output, "\n([0123ft]*)\n")
      assert(data.wins(hex, number, route), "solver returned an invalid route for level " .. number)
      won = won + 1
    end
    states, seconds = states + stats.states, seconds + stats.seconds
    print(string.format("classic %d %s search=%s states=%d route=%d expanded=%d %.3fs", number, stats.stop,
      stats.method, stats.states, stats.length, stats.expanded, stats.seconds))
  end
  print(string.format("%d/%d solved, %d states in %.3fs", won, last - first + 1, states, seconds))
end

local function frames(args)
  local entries = campaign()
  local numbers = { 3, 8, 20, 40, 60, 76, 97, 101, 122, 135, 142, 150 }
  if #args > 0 then
    numbers = {}
    for index, value in ipairs(args) do numbers[index] = positive(value) end
  end
  for _, level in ipairs(numbers) do
    local game = assert(data.game(board(entries, level), level))
    local search = solver.start(game, 12000)
    local count, slowest = 0, 0
    while search.status == "running" and count < 60 do
      local started = os.clock()
      solver.step(search, 20000)
      slowest = math.max(slowest, os.clock() - started)
      count = count + 1
    end
    print(string.format("board %d slowest frame %.0f us, frames %d, %s, %d states", level, slowest * 1000000,
      count, search.status, search.count))
  end
end

local function numVector(game)
  local output = {}
  for at = 0, 239 do
    output[at + 1], output[241 + at] = string.char(game.ground[at]), string.char(game.objects[at])
  end
  output[481] = string.char(game.player)
  return table.concat(output)
end

local function operations(mode, args)
  local rounds = positive(args[1], mode == "equal" and 100000 or 8000)
  local start, checksum = os.clock(), 0
  if mode == "equal" then
    local left, right = string.rep("\0", 240), string.rep("\0", 100) .. "\3" .. string.rep("\0", 139)
    for _ = 1, rounds do
      if string.sub(left, 1, 120) == string.sub(right, 1, 120) then checksum = checksum + 1 end
      if string.sub(left, 121) == string.sub(right, 121) then checksum = checksum + 2 end
    end
  else
    local game = assert(data.game(board(campaign(), positive(args[2], 10)), 10))
    local current = game
    start = os.clock()
    for round = 0, rounds - 1 do
      if mode == "copy" or mode == "engine" then current = rules.ShoveyCopy(game) end
      if mode == "move" or mode == "engine" then
        if rules.ShoveyMove(current, round % 4) then checksum = checksum + 1 end
      end
      if mode == "encode" or mode == "engine" then checksum = checksum + #numVector(current) end
    end
  end
  print(string.format("%s %d rounds checksum %d %.3fs", mode, rounds, checksum, os.clock() - start))
end

local function vm(args)
  local kind, value = args[1], 0
  if kind == "constant" then value = 1
  elseif kind == "large" then value = string.byte(string.rep("\0", 5) .. "\1" .. string.rep("\0", 1048570), 6)
  elseif kind == "buffer" then
    local text = string.rep("\0", 64)
    value = #string.sub(text, 1, 3) + #string.sub(text, 1, 2)
  elseif kind == "translation" then
    local text = catalog("de", true)
    value = #assert(string.match(text, "%[editor_back%]\n([^\n]+)"), "German editor_back is missing")
  else
    error("usage: bench vm constant|large|buffer|translation", 0)
  end
  print(value)
end

commands.run("bench", function(args)
  if args[1] == "frames" then table.remove(args, 1); frames(args)
  elseif args[1] == "vm" then table.remove(args, 1); vm(args)
  elseif args[1] == "copy" or args[1] == "move" or args[1] == "encode" or args[1] == "engine" or args[1] == "equal" then
    operations(table.remove(args, 1), args)
  else native(args) end
end)
