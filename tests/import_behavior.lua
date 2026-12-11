local data = require("../tools/levels/authoring")
local commands = require("../tools/levels/commands")
local edit = require("../game/editor/edit")
local drafts = require("../game/editor/drafts")
local output = assert(os.getenv("SHOVEY_IMPORT_TEST_DIR"))
local approved = assert(data.document("levels/approved.json"))
local original = { edition = "classic", width = 12, height = 20, levels = {} }
for level = 1, 3 do original.levels[level] = approved.levels[level] end
local text = data.json(original)
local path = output .. "/classic.json"
assert(data.write(path, text))
local roundTrip, raw = commands.campaign(path)
assert(data.json(roundTrip) == text and raw == text, "canonical file round trips byte for byte")

local files = {}
love = { filesystem = {
  createDirectory = function() return true end,
  read = function(name) return files[name] end,
  write = function(name, contents) files[name] = contents; return true end,
} }

local board, catalog = edit.new(), drafts.readIndex(nil)
local copy = drafts.add(catalog, 2, board)
copy.name, copy.proof = "Copy", "s"
local route = string.rep("3", 11)
assert(drafts.saveLevel(copy, board, route))
local fresh = drafts.add(catalog, 0, board)
fresh.name, fresh.proof = "Made fresh", "p"
assert(edit.paint(board, 9, 30) and drafts.saveLevel(fresh, board, route))
local function name(draft) return draft.name end
local exported, count = drafts.export(catalog, name)
assert(count == 2 and data.write(output .. "/edits.json", exported))

local collection = data.decode(exported)
collection.format, collection.edition = "shovey-levels-1", "classic"
collection.levels = { collection.levels[2] }
assert(data.write(output .. "/shared.json", data.json(collection)))
local invalid = string.gsub(exported, route, string.rep("3", 10), 1)
assert(data.write(output .. "/invalid.json", invalid))
assert(data.write(output .. "/wrong-format.json", '{"format":"other","levels":[]}'))
os.exit(0)
