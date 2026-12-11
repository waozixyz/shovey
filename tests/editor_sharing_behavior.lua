-- Port of editor_sharing_behavior.zi's orchestration and proof assertions.
local sharing = require("../game/editor/sharing")
local edit = require("../game/editor/edit")
local owner, calls, mutations, response, now = "alice", 0, 0, '{"status":"pending","request":37}', 0
local function current() return owner end
local function service(request)
  calls = calls + 1
  if not string.find(request, '"request"') then mutations = mutations + 1 else assert(string.find(request, "37")) end
  return response
end
local function start() return assert(sharing.start({ operation = "find", format = sharing.FORMAT, query = "" }, owner)) end
local work = start()
assert(calls == 0 and not sharing.poll(work, now, service, current) and calls == 1)
assert(not sharing.poll(work, now, service, current) and calls == 1)
now, response = 1, '{"status":"done","publications":[]}'
assert(sharing.poll(work, now, service, current) and calls == 2 and mutations == 1 and work.answer.status == "done")
assert(sharing.poll(work, 2, service, current) and calls == 2)
work = start(); owner = "bob"
assert(sharing.poll(work, 2, service, current) and work.error == "editor_signed_out" and calls == 2)
owner = "alice"; work = start()
assert(sharing.poll(work, 2, function() owner = "bob"; return response end, current) and work.error == "editor_signed_out")
owner = "alice"
for _, case in ipairs({ { "invalid JSON", "editor_share_failed" }, { '{"status":"failed","error":"offline"}', "editor_offline" }, { '{"status":"rejected","error":"busy"}', "editor_busy" }, { '{"status":"unavailable"}', "editor_share_unavailable" } }) do
  work = start(); assert(sharing.poll(work, 3, function() return case[1] end, current) and work.error == case[2])
end
work = start(); assert(sharing.poll(work, 3, function() return nil end, current) and work.error == "editor_share_unavailable")
work = start(); assert(sharing.poll(work, 3, function() return string.rep("x", 524289) end, current) and work.error == "editor_too_large")
assert(not sharing.start({ operation = "publish", document = string.rep("x", 262145) }, owner))
local reads = 0
work = start()
assert(sharing.poll(work, 3, service, function() reads = reads + 1; return reads < 3 and owner or "other" end) and work.error == "editor_signed_out" and not work.answer)
local board = edit.new()
local winning = sharing.level("Winning", board, "33333333333")
local losing = sharing.level("Losing", board, "2")
local document = assert(sharing.document("Fixture", { winning, losing }))
work = assert(sharing.verify(document, owner, "Trusted author"))
local saves = 0
for _ = 1, 10 do
  if sharing.step(work, function(level, source, author)
    assert(level.name == "Winning" and edit.hex(source) == edit.hex(board) and author == "Trusted author")
    saves = saves + 1; return true
  end, current) then break end
end
assert(work.added == 1 and work.refused == 1 and saves == 1)
work = assert(sharing.verify(document, owner)); owner = "bob"
assert(sharing.step(work, function() error("must not save after owner switch") end, current) and work.error == "editor_signed_out")
local invalid = sharing.level("Invalid", board, "4")
assert(not sharing.board(invalid)); invalid.route = "3"; invalid.cells[1] = "00"; assert(not sharing.board(invalid))
-- Exercise the collection/explore orchestration through the current pages.
local public = require("../game/editor/public_pages")
local drafts = require("../game/editor/account_drafts")
local account = require("../game/profile/account")
local theme = require("../game/ui/shovey_theme")
local locales = require("../game/i18n/locales")
local codec = require("../game/editor/codec")
owner = string.rep("a", 64)
account.editorOwner = current
local serviceCalls, savedCollections, imported = 0, 0, 0
account.publications = function(request) serviceCalls = serviceCalls + 1; return response end
local collection = { owner = owner, record = "private", title = "Fixture", members = { "level" }, publication = "published", visibility = "public" }
drafts.collections = function() return { collection } end
drafts.ready = function() return true end
drafts.saveCollection = function(value) assert(value == collection); savedCollections = savedCollections + 1; return true end
drafts.loadLevel = function() return board, "33333333333" end
drafts.add = function() imported = imported + 1; return { record = "imported", id = imported } end
drafts.saveLevel = function() return true end
drafts.saveIndex = function() return true end
drafts.addCollection = function() return collection end
theme.box, theme.text, theme.header, theme.scrollClip, theme.unclip = function() end, function() end, function() end, function() end, function() end
theme.font = function() return { getWidth = function(_, value) return #value * 8 end, getHeight = function() return 16 end } end
theme.clip = function() end
local clipboardText
love = { keyboard = { setTextInput = function() end, isDown = function() return false end }, system = { setClipboardText = function(value) clipboardText = value end }, graphics = { setFont = function() end, print = function() end, setColor = function() end } }
local view = { now = 0, width = 800, height = 800, page = "editor_collections", scroll = 0, targets = {}, editor = { catalog = { levels = { { record = "level", proof = "p", name = "Winning" } } } } }
function view:open(page) self.page = page end
public.open(view, "collections")
local value = view.editor.public
local function findRequest()
  value.work, value.operation = assert(sharing.start({ operation = "find", format = sharing.FORMAT }, owner)), "find"
end
response = '{"status":"pending","request":37}'
public.open(view, "explore")
assert(value.work and value.operation == "find" and serviceCalls == 0)
public.pump(view)
assert(serviceCalls == 1 and value.work.id == 37)
public.pump(view); assert(serviceCalls == 1)
view.now, response = 1, '{"status":"done","publications":[]}'
public.pump(view); assert(not value.work and value.status == "editor_found_none" and serviceCalls == 2)
findRequest(); response = '{"status":"done"}'; public.pump(view)
assert(value.status == "editor_share_failed" and not value.work)
value.work, value.operation = assert(sharing.start({ operation = "fetch", id = "published" }, owner)), "fetch"
response = codec.encode({ status = "done", publication = { id = "published", format = sharing.FORMAT, title = "Fixture", visibility = "public", author = { alias = "Ada", public_id = owner } }, document = document })
public.pump(view)
for _ = 1, 10 do public.pump(view) end
assert(value.status == "editor_imported" and value.added == 1 and value.refused == 1 and imported == 1)
-- The actual Copy control emits a complete collection with the proven route.
value.collection = collection.record
locales.select("en")
view.targets = {}; public.collections(view)
local copyLabel = locales.text("editor_copy")
for _, target in ipairs(view.targets) do if target.id == copyLabel then target.action() end end
local copied = assert(codec.read(clipboardText))
assert(copied.format == sharing.FORMAT and copied.title == collection.title and #copied.levels == 1 and copied.levels[1].route == "33333333333")
-- Busy collection controls cannot issue another publication mutation.
findRequest(); local beforeBusy = serviceCalls
for _, target in ipairs(view.targets) do if target.id == locales.text("editor_publish_again") then target.action() end end
assert(value.status == "editor_busy" and serviceCalls == beforeBusy)
value.work = nil
-- Reopening a missing publication clears its stale id without a mutation.
value.work, value.operation = assert(sharing.start({ operation = "fetch", id = "published" }, owner)), "inspect"
value.work.collection = collection.record
response = '{"status":"failed","error":"not-found"}'; public.pump(view)
assert(collection.publication == "" and value.status == "editor_unpublished" and savedCollections > 0)
findRequest(); local beforeCalls = serviceCalls; owner = string.rep("b", 64); public.pump(view)
assert(view.editor.public == nil and serviceCalls == beforeCalls)
print("Editor sharing: one mutation, timed request polling, stale ownership, malformed replies and exact winning-route admission passed")
os.exit(0)
