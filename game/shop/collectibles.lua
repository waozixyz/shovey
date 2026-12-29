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

local retryAt, snapshot
function collectibles.read()
  retryAt = nil
  markedOwner = account.owner()
  marks = read(recordName(markedOwner))
  return marks ~= nil
end

-- Journal drawing and achievements share one current-owner snapshot. An
-- unavailable file is not an empty book, so callers can retry it later.
function collectibles.snapshot(now)
  local owner = account.owner()
  if not owner then return nil end
  if markedOwner ~= owner or not marks then
    if markedOwner == owner and now and retryAt and now < retryAt then return nil end
    if not collectibles.read() then
      retryAt = now and now + 1
      return nil
    end
  end
  if not snapshot or snapshot.marks ~= marks then
    snapshot = { marks = marks, count = 0 }
    for index in marks:gmatch("()1") do
      if items[index] then
        snapshot[index] = true
        snapshot.count = snapshot.count + 1
      end
    end
  end
  return snapshot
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

function collectibles.pending(pending, owner, index)
  while pending do
    if pending.owner == owner and (not index or pending.index == index) then return true end
    pending = pending.next
  end
  return false
end

-- The separate file only exists while the main book cannot be saved.
function collectibles.defer(index, owner)
  local name = recordName(owner)
  if not name or not items[index] then return false end
  local key = name .. ".pending"
  local saved = read(key)
  if not saved then return false end
  local updated = mark(saved, index)
  return updated == saved or storage.write(key, updated)
end

local function recover(owner)
  local name = recordName(owner)
  if not name then return false end
  local key = name .. ".pending"
  local earned, missing = read(key)
  if missing then return true end
  if not earned or earned:find("1", #items + 1) then return false end
  local result = merge(owner, earned)
  if result < 0 then return false end
  -- The book is durable before removal, so interrupted cleanup is idempotent.
  return storage.restore(key, nil), result == 1
end

function collectibles.pump(view)
  local owner = account.owner()
  if not owner or view.bookRecovered == owner then return end
  if view.bookRetryOwner == owner and view.now < view.bookRetryAt then return end
  if collectibles.pending(view.pendingCollectible, owner) then return end
  local done, changed = recover(owner)
  if changed and view.achievements then view.achievements.dirty = true end
  if done then view.bookRecovered = owner end
  view.bookRetryOwner, view.bookRetryAt = owner, view.now + 1
end

function collectibles.join(previous, owner)
  if not recover(previous) then return false end
  local earned = read(recordName(previous))
  return earned ~= nil and merge(owner, earned) >= 0
end

function collectibles.available(level, owner, pending, cell, now)
  local index = onLevel[level]
  if not index or (cell and items[index].cell ~= cell) then return end
  if owner == nil then owner = account.owner() end
  if owner == nil or collectibles.pending(pending, owner, index) then return end
  if now and owner == account.owner() then
    local book = collectibles.snapshot(now)
    if not book or not book[index] then return index end
  elseif not collectibles.found(index, owner) then return index end
end

collectibles.onLevel = onLevel
collectibles.items = items
return collectibles
