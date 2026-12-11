-- Port of editor_field_behavior.zi's Unicode and committed-name assertions.
local field = require("../game/editor/field")
local value = field.new("AéB", 64)
value.anchor, value.cursor = 1, 3
assert(field.insert(value, "🍎") and value.text == "A🍎B" and value.cursor == 5 and value.anchor == 5)
field.key(value, "left", true, false)
assert(value.cursor == 1 and value.anchor == 5)
assert(field.key(value, "return") == "commit" and field.key(value, "escape") == "blur")
value = field.new("AéB", 6)
assert(not field.insert(value, "🍎") and value.text == "AéB" and value.cursor == 4)
field.key(value, "a", false, true)
assert(field.insert(value, "ééé") and #value.text == 6 and not field.insert(value, "x"))
assert(not field.insert(value, string.char(255)) and value.text == "ééé")
value = field.new("o" .. string.char(255) .. "d")
assert(field.key(value, "return") == "commit" and string.byte(value.text, 2) == 255)
field.key(value, "a", false, true); assert(field.insert(value, "new") and value.text == "new")
local copied = ""
local clipboard = { write = function(text) copied = text end, read = function() return "🍎" end }
value = field.new("Café")
field.key(value, "a", false, true); field.key(value, "x", false, true, clipboard)
assert(value.text == "" and copied == "Café")
field.key(value, "v", false, true, clipboard); assert(value.text == "🍎")
assert(field.insert(value, "é") and value.text == "🍎é")
local font = { getWidth = function(_, text) return #text * 8 end }
value = field.new("abcdefghijklmnop")
field.layout(value, font, 60); assert(value.scroll > 0)
field.key(value, "home"); field.layout(value, font, 60); assert(value.cursor == 0 and value.scroll == 0)
local drafts = require("../game/editor/account_drafts")
local public = require("../game/editor/public_pages")
local saved, collection = 0, { record = "fixture", title = "Before", members = {} }
drafts.collections = function() return { collection } end
drafts.saveCollection = function() saved = saved + 1; return true end
love = { keyboard = { isDown = function() return false end, setTextInput = function() end }, system = {} }
local view = { now = 1, page = "editor_collections", editor = { public = { collection = "fixture", title = field.new("  Café 🍎  "), focus = "title" } } }
assert(collection.title == "Before" and saved == 0)
assert(public.key(view, "return") and collection.title == "Café 🍎" and saved == 1)
view.editor.public.focus = "title"
assert(public.key(view, "return") and saved == 1)
view.editor.public.focus, view.editor.public.composition = "title", "é"
view.editor.public.title = field.new("Composing")
assert(public.key(view, "return") and saved == 1)
public.textinput(view, "é"); assert(public.key(view, "return") and saved == 1)
view.now = 2; assert(public.key(view, "return") and collection.title == "Composingé" and saved == 2)
local selection = require("../game/editor/text_selection")
local selected = field.new("Café 🍎\nSecond line", 100)
local textFont = { getWidth = function(_, text) return #text * 8 end, getHeight = function() return 10 end }
selection.layout(selected, textFont, 80)
selection.point(selected, 0, 0, false)
selection.key(selected, "right", true, false, function() end)
selection.key(selected, "right", true, false, function() end)
local copiedSelection
selection.key(selected, "c", false, true, function(text) copiedSelection = text end)
assert(copiedSelection == "Ca" and selected.text == "Café 🍎\nSecond line")
selection.key(selected, "a", false, true, function() end)
selection.key(selected, "c", false, true, function(text) copiedSelection = text end)
assert(copiedSelection == selected.text)
selection.key(selected, "home", false, true, function() end)
selection.key(selected, "down", true, false, function() end)
assert(selected.cursor > 0 and selected.anchor == 0 and selection.scroll(selected, 0, 8) > 0)
print("Editor field: Unicode replacement, capacity, selection, clipboard, scroll, malformed legacy bytes, committed rename and IME passed")
os.exit(0)
