-- Exercise the editor's revision cursor with an isolated profile and no disk I/O.
local drafts = require("../game/editor/account_drafts")
local account = require("../game/profile/account")
local codec = require("../game/editor/codec")
local sharing = require("../game/editor/sharing")
local files = {}
love = { filesystem = {
  read = function(path) return files[path] end,
  write = function(path, data) files[path] = data; return true end,
  createDirectory = function() return true end,
} }
local version, records, busy, lists = 0, {}, "", 0
local title, writes = "Mine", 0
local level = { id = string.rep("a", 32), format = sharing.FORMAT, edition = "classic", title = "First" }
local group = { id = string.rep("b", 32), format = sharing.FORMAT, edition = "collection" }
account.editorOwner = function() return string.rep("c", 64) end
account.levelRecords = function(payload)
  local request = codec.read(payload)
  if request.operation == busy then busy = ""; return '{"status":"busy"}' end
  if request.operation == "status" then return codec.encode({ status = "done", revision = version }) end
  if request.operation == "list" then
    lists = lists + 1
    return codec.encode({ status = "done", records = records })
  end
  if request.operation == "put" then
    assert(request.id == group.id)
    title, writes = request.document.title, writes + 1
    return '{"status":"done"}'
  end
  assert(request.operation == "get" and request.id == group.id)
  return codec.encode({ status = "done", document = { title = title, members = { level.id } } })
end
assert(drafts.pump(0) and drafts.ready())
version, records, busy = 1, { level }, "list"
assert(not drafts.pump(1) and #drafts.catalog().levels == 0)
assert(drafts.pump(2), "retry the same revision after a busy list")
assert(drafts.catalog().levels[1].name == "First")
version, level.title, records, busy = 2, "Edited", { level, group }, "get"
assert(not drafts.pump(3) and drafts.catalog().levels[1].name == "First", "keep the last complete catalog")
assert(drafts.pump(4) and drafts.catalog().levels[1].name == "Edited")
assert(drafts.collections()[1].members[1] == level.id)
local before = lists
assert(not drafts.pump(5) and lists == before)
-- A local save can match the last upload even though another device changed it.
local function rename(name)
  local collection = drafts.collections()[1]
  collection.title = name
  assert(drafts.saveCollection(collection))
end
rename("River")
drafts.pump(6)
assert(title == "River" and writes == 1)
version, title = 3, "Lake"
assert(drafts.pump(7) and drafts.collections()[1].title == "Lake")
rename("River")
drafts.pump(8)
assert(title == "River" and writes == 2, "restoring the previous title must sync")
version, records = 4, {}
assert(drafts.pump(9) and #drafts.catalog().levels == 0 and #drafts.collections() == 0)
print("Editor sync: retried interrupted reads and applied creation, edit and deletion")
os.exit(0)
