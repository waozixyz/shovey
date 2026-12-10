local drafts = require("../editor/drafts")
local migration = {}
local marker = "legacy-import.v1"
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
  if love.filesystem.getInfo(marker, "file") then return true end
  local root = os.getenv("ARCADE_DATA")
  if not root or root == "" then
    root = love.filesystem.getAppdataDirectory()
    if love.system.getOS() ~= "Android" then root = root .. "/arcade" end
  end
  if string.sub(root, 1, 1) ~= "/" then root = love.filesystem.getWorkingDirectory() .. "/" .. root end
  return import(root, "shovey-player", settings) and import(root, "shovey", classic) and
    import(root, "shovey-editor", editor) and love.filesystem.write(marker, "1")
end

return migration
