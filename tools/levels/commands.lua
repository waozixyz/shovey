local data = require("./authoring")
local process = require("ziran/process")
local commands = {}

function commands.args()
  local words = process.argv()
  local args = {}
  for at = 2, #words do args[#args + 1] = words[at] end
  return args
end

function commands.count(value)
  if not value or not string.match(value, "^%d+$") then return nil end
  local number = tonumber(value)
  if number and number > 0 and number <= 175 then return number end
end

function commands.options(args, appendAllowed)
  local options = { directory = "levels", generate = true, operands = {} }
  local at = 1
  while at <= #args do
    local argument = args[at]
    if argument == "--levels" then
      at = at + 1
      options.directory = assert(args[at], "--levels requires a directory")
    elseif argument == "--no-generate" then
      options.generate = false
    elseif argument == "--append" and appendAllowed then
      options.append = true
    elseif argument ~= "-" and string.sub(argument, 1, 1) == "-" then
      error("unknown argument " .. argument, 0)
    else
      options.operands[#options.operands + 1] = argument
    end
    at = at + 1
  end
  return options
end

function commands.campaign(path)
  local doc, text = data.document(path)
  assert(doc and doc.edition == "classic", "the level file is not Classic's")
  assert(type(doc.levels) == "table" and #doc.levels >= 1 and #doc.levels <= 175, "invalid Classic level list")
  for number, level in ipairs(doc.levels) do
    assert(level.number == number, "the level file's numbers have gaps")
    assert(data.entry(level), "level " .. number .. " has invalid board rows")
  end
  return doc, text
end

function commands.save(options, path, doc, original, previews)
  assert(data.write(path, data.json(doc), original), "the level file changed or could not be written; run again")
  if not options.generate then return end
  local directory = data.quote(options.directory)
  if not data.exec("python3 tools/levels/levels.py validate --levels " .. directory) then
    error("the saved campaign failed validation", 0)
  end
  if previews and not data.exec("python3 tools/levels/levels.py previews --levels " .. directory) then
    error("the campaign was saved, but its preview pictures could not be drawn", 0)
  end
end

function commands.run(name, main)
  local ok, issue = pcall(main, commands.args())
  if not ok then
    io.stderr:write(name .. ": " .. tostring(issue) .. "\n")
    os.exit(1)
  end
end

return commands
