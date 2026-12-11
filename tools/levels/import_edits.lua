-- import-edits [--append] [--no-generate] [--levels DIR] [EXPORT|-]
local data = require("./authoring")
local commands = require("./commands")
local edit = require("../../game/editor/edit")
local rules = require("../../game/puzzle/rules")

local function check(entry, collection, index)
  local name = "level " .. index .. " "
  assert(type(entry) == "table" and (collection or entry.edition == "classic"), name .. "is not Classic")
  assert(not entry.number or (type(entry.number) == "number" and entry.number % 1 == 0 and
    entry.number >= 1 and entry.number <= 175), name .. "does not have a story level number")
  assert(not entry.name or type(entry.name) == "string", name .. "name is not text")
  local rows = {}
  for _, layer in ipairs({ "cells", "tiles", "decorations" }) do
    if entry[layer] then
      assert(type(entry[layer]) == "table", name .. "has invalid " .. layer)
      rows[layer] = {}
      for row, value in ipairs(entry[layer]) do
        assert(type(value) == "string", name .. "has an invalid row")
        rows[layer][row] = string.lower(value)
      end
    end
  end
  local raw = assert(data.entry(rows), name .. "does not have valid board rows")
  local board = assert(edit.read(raw), name .. "cannot be read")
  local players, homes = 0, 0
  for at = 0, 239 do
    local kind = board.ground[at]
    local edge = at % 12 == 0 or at % 12 == 11 or at < 12 or at >= 228
    assert(not edge or kind == 12 or (kind == 0 and board.tiles[at] == 12), name .. "must keep its wall ring")
    assert(rules.ShoveyCellKind(kind) and kind ~= 22 and kind ~= 24 and kind ~= 32, name .. "starts with an invalid piece")
    if kind == 10 then players = players + 1 end
    if kind == 7 then homes = homes + 1 end
  end
  assert(players == 1 and homes > 0, name .. "needs exactly one Shovey and a home")
  assert(data.wins(raw, 1, entry.route), name .. "route does not win")
  return data.hex(board)
end

commands.run("import-edits", function(args)
  local options = commands.options(args, true)
  assert(#options.operands <= 1, "usage: import-edits [--append] [--no-generate] [--levels DIR] [EXPORT|-]")
  local source = options.operands[1] or "-"
  local exported = data.decode(data.read(source == "-" and "/dev/stdin" or source))
  assert(exported and (exported.format == "shovey-edits-1" or exported.format == "shovey-levels-1"),
    "expected a Shovey Editor export or level collection")
  local collection = exported.format == "shovey-levels-1"
  assert(not collection or exported.edition == "classic", "the collection is not Classic")
  assert(type(exported.levels) == "table" and #exported.levels >= 1 and #exported.levels <= 175, "invalid export level list")
  local path = options.directory .. "/classic.json"
  local campaign, original = commands.campaign(path)
  for index, entry in ipairs(exported.levels) do
    local hex = check(entry, collection, index)
    local destination = not options.append and entry.number or nil
    if destination then
      assert(destination <= #campaign.levels, "level " .. index .. " refers to a missing story level")
    else
      destination = #campaign.levels + 1
      assert(destination <= 175, "the campaign has no more places")
    end
    campaign.levels[destination] = data.put({ number = destination }, hex, entry.route)
  end
  commands.save(options, path, campaign, original, true)
  print(string.format("imported %d proven levels", #exported.levels))
end)
