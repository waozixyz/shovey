local drafts = require("../editor/drafts")
local migration = {}
local marker = "legacy-import.v1"
local walletMarker = "legacy-wallet-import.v1"
local mountpoint = "legacy-shovey-records"

local function copy(source, target)
  if love.filesystem.getInfo(target) then return true end
  local path = mountpoint .. "/" .. source
  if not love.filesystem.getInfo(path, "file") then return true end
  local value = love.filesystem.read(path)
  return value ~= nil and love.filesystem.write(target, value)
end

local function import(root, app, importer)
  local path = root .. "/games/arcade." .. app .. "/records"
  if not love.filesystem.mountFullPath(path, mountpoint, "read", true) then return true end
  local ok = importer()
  love.filesystem.unmountFullPath(path)
  return ok
end

local function settings()
  for _, name in ipairs({ "sound", "controls", "language", "level-updates" }) do
    if not copy(name, name) then return false end
  end
  return true
end

local function classic()
  for _, name in ipairs({ "local.campaign", "local.guide.seen", "local.path.meta", "campaign", "rewards", "route.choice",
    "local.secret29a", "local.secret175a", "local.secret175b",
    "reward.chest.opened", "reward.chest.claimed", "reward.campaign.opened", "reward.campaign.claimed",
    "collectibles.v1.guest", "completion.coins.v1.guest", "shop.v1.guest", "earned.shovey.daily-chest.guest.v1" }) do
    if not copy(name, name) then return false end
  end
  return settings()
end

local function reminderSettings()
  for _, name in ipairs({ "chest.reminder.enabled", "chest.reminder.time", "chest.reminder.permission" }) do
    if not copy(name, name) then return false end
  end
  return true
end

local function wallet()
  for _, name in ipairs(love.filesystem.getDirectoryItems(mountpoint)) do
    local owner = string.match(name, "^shop%.v1%.([0-9a-f]+)$") or
      string.match(name, "^collectibles%.v1%.([0-9a-f]+)$") or
      string.match(name, "^completion%.coins%.v1%.([0-9a-f]+)$") or
      string.match(name, "^earned%.shovey%.daily%-chest%.account%.([0-9a-f]+)%.v1$")
    if owner and #owner == 64 and not copy(name, name) then return false end
  end
  return reminderSettings()
end

local function editor()
  if love.filesystem.getInfo("editor/classic-levels") then return true end
  local raw = love.filesystem.read(mountpoint .. "/classic-levels")
  if raw == nil then return true end
  local catalog = drafts.readIndex(raw)
  if not catalog then return false end
  for _, draft in ipairs(catalog.levels) do
    local name = "classic-" .. draft.id
    local target = "editor/" .. name
    if not copy(name, target) or not love.filesystem.getInfo(target, "file") then return false end
  end
  return copy("classic-levels", "editor/classic-levels")
end

function migration.run()
  local migrated = love.filesystem.getInfo(marker, "file")
  local migratedWallet = love.filesystem.getInfo(walletMarker, "file")
  if migrated and migratedWallet then return true end
  local root = os.getenv("ARCADE_DATA")
  if not root or root == "" then
    root = love.filesystem.getAppdataDirectory()
    if love.system.getOS() ~= "Android" then root = root .. "/arcade" end
  end
  local windows = love.system.getOS() == "Windows"
  if windows then root = string.gsub(root, "\\", "/") end
  if string.sub(root, 1, 1) ~= "/" and not (windows and string.match(root, "^[A-Za-z]:/")) then
    root = love.filesystem.getWorkingDirectory() .. "/" .. root
  end
  if not migrated and not (import(root, "shovey-player", settings) and import(root, "shovey", classic) and
    import(root, "shovey-editor", editor) and love.filesystem.write(marker, "1")) then
    return false
  end
  return migratedWallet ~= nil or (import(root, "shovey-player", reminderSettings) and import(root, "shovey", wallet) and
    love.filesystem.write(walletMarker, "1") and love.filesystem.flush())
end

return migration
