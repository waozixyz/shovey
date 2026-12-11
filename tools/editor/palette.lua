local kinds = { 10, 0, 12, 7, 9, 57, 58, 122, 84, 18, 1, 2, 3, 4, 5, 6,
44, 45, 46, 47, 48, 49, 15, 16, 17, 50, 51, 52, 19, 21, 56, 13, 131, 132, 133, 134, 14, 92, 123, 93, 107, 124, 108, 110, 125, 111, 113, 126, 114,
104, 116, 118, 120, 106, 33, 34, 8, 73, 74, 75, 85, 86, 87, 11, 25, 26, 28, 27, 29, 30, 31, 20, 23,
35, 36, 37, 38, 53, 54, 55, 39, 143, 144, 145, 146, 147, 40, 148, 149, 150, 151, 152, 153, 154, 155, 156,
65, 66, 67, 68, 69, 70, 71, 72, 62, 60, 61, 63, 64, 76, 82, 83, 88, 89, 90, 91,
135, 136, 137, 138, 139, 140, 141, 142, 158, 159, 160, 161, 165 }
local names = { "Shovey", "Floor", "Wall", "Home", "Crate", "Flowers", "Grass tufts", "Boulder", "Tree", "Crate goal",
"Red ball", "Blue ball", "Green ball", "Red pit", "Blue pit", "Green pit",
"Cyan ball", "Purple ball", "Yellow ball", "Cyan pit", "Purple pit", "Yellow pit",
"Red paint", "Blue paint", "Green paint", "Cyan paint", "Purple paint", "Yellow paint",
"Star", "Apple", "Cherry", "Green button", "Blue button", "Red button", "Yellow button", "Purple button", "Mossy wall", "Orange gate", "Open orange gate", "Orange lever", "Red gate", "Open red gate", "Red lever", "Blue gate", "Open blue gate", "Blue lever", "Green gate", "Open green gate", "Green lever", "Door", "Red door", "Blue door", "Green door", "Lantern", "Key", "Lock",
"Teleporter", "Cyan portal", "Purple portal", "Yellow portal", "Red portal", "Green portal", "Orange portal", "Trail", "Reverse", "Ammunition", "Target", "Charger", "Moving block",
"Block path", "Used block path", "Sensor", "Closed sensor", "Slide", "Red block", "Blue block",
"Yellow block", "Cyan block", "Purple block", "Green block", "Red block goal", "Blue block goal", "Yellow block goal",
"Cyan block goal", "Purple block goal", "Green block goal", "Mirror Shovey", "Boat", "Floating crate",
"Mirror", "Mirror", "Laser", "Laser", "Laser", "Laser", "Laser receiver",
"Pit", "Arrow left", "Arrow up", "Arrow right", "Arrow down", "Ice", "Cracked floor", "Bomb crate",
"Cracked wall", "Checker floor", "Striped floor", "Mossy wall", "Water", "Torch wall", "Duck", "Turtle", "Crab", "Goldfish", "Koi", "Minnow",
"Mushrooms", "Fallen leaves", "Bluebells", "Lily pads", "Berry bush", "Flower pot", "Barrel", "Tree stump",
"Pine", "Fallen log", "Mossy boulder", "Fern", "Crystals" }

local palette = { names = {}, tabs = { {}, {}, {} } }
for at, kind in ipairs(kinds) do palette.names[kind] = names[at] end
local rules = require("../../game/puzzle/rules")
local tileKinds = { 0, 103, 99, 100, 101, 102, 77, 162, 163, 78, 60, 61, 70, 64, 65, 166,
  4, 5, 6, 47, 48, 49, 12, 14, 95, 127, 96, 128, 97, 129, 98, 130, 164 }
local tileNames = { "Stone floor", "Mossy floor", "Slate floor", "Brick floor", "Sandstone floor", "Timber floor",
  "Grass", "Forest floor", "Cave floor", "Sand", "Checker", "Stripes", "Ice", "Water", "Abyss", "Lava",
  "Red pit", "Blue pit", "Green pit", "Cyan pit", "Purple pit", "Yellow pit", "Stone wall", "Mossy stone",
  "Slate wall", "Mossy slate", "Brick wall", "Mossy brick", "Sandstone wall", "Mossy sand", "Timber wall", "Mossy timber", "Cave wall" }
for index, kind in ipairs(tileKinds) do
  palette.tabs[1][#palette.tabs[1] + 1] = { kind = kind, brush = kind + 256, name = tileNames[index] }
end
for index, kind in ipairs(kinds) do
  if kind == 0 or (not rules.ShoveyTerrain(kind) and kind ~= 62) then
    palette.tabs[2][#palette.tabs[2] + 1] = { kind = kind,
      brush = kind + (kind ~= 0 and rules.ShoveyDecoration(kind) and 512 or 0),
      name = kind == 0 and "Erase object" or names[index] }
  end
end
for index, kind in ipairs({ 167, 168, 169, 170, 171, 172 }) do
  palette.tabs[2][#palette.tabs[2] + 1] = { kind = kind, brush = kind,
    name = ({ "Bees", "Hive", "Shooter left", "Shooter up", "Shooter right", "Shooter down" })[index] }
end

return palette
