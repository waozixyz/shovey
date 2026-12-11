local keepsakes = require("../src/island/lua/island_keepsakes")
local kinds = require("../src/island/lua/island_kinds")
local art = require("../src/island/lua/island_art")
local theme = require("../game/ui/shovey_theme")

local pictures, captions, names = {}, {}, {}
local function noop() end
theme.box, theme.scrollClip, theme.unclip = noop, noop, noop
theme.text = function(text) captions[text] = true end
theme.action = function(_, _, _, _, _, _, close) close() end
art.draw = function(path, _, _, width, height, _, tint)
  assert(width > 0 and width == height)
  pictures[#pictures + 1] = { path = path, tint = tint }
end

local function words(key)
  assert(key ~= "island_catalog_unknown" and not key:match("_hint$"))
  if key:match("^island_keepsake_") then names[#names + 1] = key end
  return key
end

local first, second = kinds.IslandKeepsakeKind(0), kinds.IslandKeepsakeKind(1)
local levels, catalog = { [0] = 15, [1] = 98 }, keepsakes.new()
local view = { island = {}, scroll = 0 }
local function draw(width, found)
  pictures, captions, names = {}, {}, {}
  view.island.book = true
  keepsakes.book(view, catalog, levels, 0, 0, width, 640, words)
  assert(#pictures == 2 and pictures[1].path == assert(art.picture(first)) and pictures[2].path == assert(art.picture(second)))
  assert(captions["island_catalog_count: " .. found .. " / 2"] and #names == found and not view.island.book)
end

for _, width in ipairs({ 320, 900 }) do
  draw(width, 0)
  assert(pictures[1].tint == 0x1c2230ff and pictures[2].tint == 0x1c2230ff)
end

assert(keepsakes.earnFound(catalog, 1) and not keepsakes.earnFound(catalog, 1))
draw(320, 1)
assert(names[1] == keepsakes.key(first) and captions[names[1]] and not captions[keepsakes.key(second)])
assert(pictures[1].tint == nil and pictures[2].tint == 0x1c2230ff)
print("Island sticker book: narrow and wide layouts, authored entries, concealed names and earned art passed")
os.exit(0)
