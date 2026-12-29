local account = require("../profile/account")
local storage = require("./storage")
local collectibles = {}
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
local marks, markedOwner
for index, item in ipairs(items) do
  local id = item[1]
  onLevel[item[2]] = index
  item.cell = item[3]
  item.icon = "assets/shovey/collectibles/" .. id .. ".png"
  item.name = "shovey_item_" .. string.gsub(id, "-", "_")
  item.line = item.name .. "_line"
end

local function recordName(owner)
  if owner == "" then return "collectibles.v1.guest" end
  if type(owner) == "string" and #owner == 64 and not string.find(owner, "[^0-9a-f]") then
    return "collectibles.v1." .. owner
  end
end

local function read(name)
  local value, missing = storage.read(name)
  if missing then
    return string.rep("0", 64), true
  elseif value and #value == 64 and not string.find(value, "[^01]") then
    return value
  end
end

function collectibles.read()
  markedOwner = account.owner()
  marks = read(recordName(markedOwner))
  return marks ~= nil
end

function collectibles.found(index, owner)
  local active = account.owner()
  if owner == nil then owner = active end
  if owner ~= active then
    local saved = read(recordName(owner))
    return saved ~= nil and string.sub(saved, index, index) == "1"
  end
  if markedOwner ~= owner or not marks then collectibles.read() end
  return marks ~= nil and string.sub(marks, index, index) == "1"
end

local function store(owner, name, current, missing, nextMarks)
  if current == nextMarks then return 0 end
  local durable, staged = storage.write(name, nextMarks)
  if not durable then
    if staged then
      if missing then storage.restore(name) else storage.restore(name, current) end
    end
    if markedOwner == owner then marks = nil end
    return -1
  end
  if account.owner() == owner then marks, markedOwner = nextMarks, owner end
  return 1
end

local function mark(current, index)
  if current:sub(index, index) == "1" then return current end
  return current:sub(1, index - 1) .. "1" .. current:sub(index + 1)
end

function collectibles.record(index, owner)
  if not items[index] then return 0 end
  if owner == nil then owner = account.owner() end
  local name = recordName(owner)
  local current, missing = read(name)
  if not current then return -1 end
  return store(owner, name, current, missing, mark(current, index))
end

-- Import only known items. Leave the other owner's reserved bits untouched.
local function merge(owner, earned)
  if not earned:find("1") then return 0 end
  local name = recordName(owner)
  local current, missing = read(name)
  if not current then return -1 end
  local merged = current
  for index in earned:gmatch("()1") do
    if items[index] then merged = mark(merged, index) end
  end
  return store(owner, name, current, missing, merged)
end

function collectibles.join(previous, owner)
  local earned = read(recordName(previous))
  return earned ~= nil and merge(owner, earned) >= 0
end

function collectibles.pending(pending, owner, index)
  while pending do
    if pending.owner == owner and (not index or pending.index == index) then return true end
    pending = pending.next
  end
  return false
end

function collectibles.available(level, owner, pending, cell)
  local index = onLevel[level]
  if not index or (cell and items[index].cell ~= cell) then return end
  if owner == nil then owner = account.owner() end
  if owner ~= nil and not collectibles.pending(pending, owner, index) and not collectibles.found(index, owner) then
    return index
  end
end

collectibles.items = items
return collectibles
