-- The game must find every sprite of atlas.json in atlas.frames.
local fixture = require("./test_support")
local json = require("../game/puzzle/json")
local atlas = require("../game/ui/sprite_atlas")

local loads = 0
love = {
  filesystem = { read = fixture.read },
  graphics = {
    newImage = function(path) loads = loads + 1; return { path = path, setFilter = function() end } end,
  },
}
local sheet = atlas.load()
print("Sprite pages loaded before first lookup", loads)
assert(loads == 1)
local description = json.decode(fixture.read("assets/shovey/sprites/atlas.json"))
local count = 0
local function page(entry)
  for name, frame in pairs(entry.frames) do
    local found, source = sheet.frames[name], sheet.sources[name]
    for edge = 1, 4 do assert(found[edge] == frame[edge], name) end
    assert(source.image.path == "assets/shovey/sprites/" .. entry.image, name)
    assert(source.width == entry.size[1] and source.height == entry.size[2], name)
    count = count + 1
  end
end
page(description)
for _, entry in ipairs(description.pages) do page(entry) end
assert(count > 2000 and loads == 1 + #description.pages)
for _, name in ipairs({ "", "a", "portrait/", "zz", string.rep("x", 40) }) do
  assert(sheet.frames[name] == nil, "found a sprite that does not exist")
end
print("Sprites: " .. count .. " frames match the atlas description")
os.exit(0)
