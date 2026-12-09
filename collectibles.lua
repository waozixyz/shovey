local collectibles = {}
local record = "collectibles.v1.guest"
local items = {
  { "lucky-pebble", 4, 5 * 12 + 4 },
  { "rusty-key", 15, 14 * 12 + 3 },
  { "message-bottle", 26, 10 * 12 + 7 },
  { "four-leaf-clover", 40, 7 * 12 + 1 },
  { "snail-shell", 53, 18 * 12 + 5 },
  { "golden-feather", 63, 5 * 12 + 2 },
  { "giant-acorn", 72, 8 * 12 + 1 },
  { "silver-pinecone", 83, 18 * 12 + 5 },
  { "honeycomb", 93, 3 * 12 + 10 },
  { "firefly-jar", 97, 16 * 12 + 4 },
  { "frost-leaf", 98, 10 * 12 + 6 },
  { "glow-crystal", 108, 10 * 12 + 10 },
  { "tiny-fossil", 124, 2 * 12 + 1 },
  { "chipped-teacup", 143, 5 * 12 + 2 },
  { "sleepy-starfish", 158, 1 * 12 + 9 },
  { "brass-compass", 170, 1 * 12 + 2 },
}
local onLevel = {}
local marks
for index, item in ipairs(items) do
  local id = item[1]
  onLevel[item[2]] = index
  item.cell = item[3]
  item.icon = "assets/shovey/collectibles/" .. id .. ".png"
  item.name = "shovey_item_" .. string.gsub(id, "-", "_")
  item.line = item.name .. "_line"
end

function collectibles.read()
  local value = love.filesystem.read(record)
  if not value and not love.filesystem.getInfo(record) then
    marks = string.rep("0", 64)
  elseif value and #value == 64 and not string.find(value, "[^01]") then
    marks = value
  else
    return false
  end
  return true
end

function collectibles.found(index)
  return marks and string.sub(marks, index, index) == "1"
end

function collectibles.record(index)
  if not collectibles.read() then
    return -1
  end
  if collectibles.found(index) then
    return 0
  end
  local nextMarks = string.sub(marks, 1, index - 1) .. "1" .. string.sub(marks, index + 1)
  if not love.filesystem.write(record, nextMarks) then
    return -1
  end
  marks = nextMarks
  return 1
end

function collectibles.available(level)
  local index = onLevel[level]
  if index and not collectibles.found(index) then
    return index
  end
end

collectibles.items = items
return collectibles
