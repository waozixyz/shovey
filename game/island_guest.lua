-- Shovey Island as a compiled guest image: the player opens it through
-- embedded-app with fixed grants, keeps its records in the game's save
-- folder and drives it with one short command per frame or input. The
-- guest draws itself, so the wrapper only forwards the player's events.
local guest = require("./island_guest.ts")
local locales = require("./i18n/locales")
local account = require("./profile/account")
local packageClient = require("./profile/island_package")
local unlockClient = require("./profile/island_unlock")
local json = require("./puzzle/json")
local island = {}

-- The pinned guest image in the build folder with the descriptor its build
-- wrote beside it (sha256 and bytes); a build that carries Island places
-- both there, public builds leave them out. packaging/island.json, the
-- published artifact descriptor, is never read or written here.
local IMAGE = "build/shovey-island.zx"
local DESCRIPTOR = "build/shovey-island.json"
local COVER = "assets/player/shovey-island-logo.png"
local LEGACY_FOLDER = "/games/arcade.shovey-island/records"

-- The record names Island keeps: its five fixed records, one result per
-- level and one map per island. The broker declines anything else.
local RECORD_NAMES = {
  ["local.campaign"] = true, ["local.island.guide"] = true,
  ["local.island.catalog"] = true, ["legacy-import.v1"] = true,
  ["island-levels"] = true,
}

local function islandRecord(name)
  if type(name) ~= "string" or #name > 64 then return false end
  return RECORD_NAMES[name] or
    string.match(name, "^result%.%d+$") ~= nil or
    string.match(name, "^island%-%d+$") ~= nil
end

local app, appOwner, entry, package, unlock, localDev, initialized
local openWaiting, pollAt = nil, 0
local intent, opening

local function muted()
  return love.filesystem.read("sound") == "muted"
end

-- Island's records live under island/ in the game's save folder, where the
-- inline build kept them.
local function read(name)
  if not islandRecord(name) then return "" end
  local value = love.filesystem.read("island/" .. name)
  return type(value) == "string" and value or ""
end

local function write(name, text)
  if not islandRecord(name) or #text > 4 * 1024 * 1024 then return false end
  love.filesystem.createDirectory("island")
  return love.filesystem.write("island/" .. name, text) == true
end

local function sound(set)
  return love.filesystem.write("sound", set and "muted" or "on") == true
end

local function textInput(on)
  love.keyboard.setTextInput(on)
  return true
end

local function legacyRoot()
  local root = os.getenv("ARCADE_DATA")
  if not root or root == "" then root = love.filesystem.getAppdataDirectory() .. "/arcade" end
  if string.sub(root, 1, 1) ~= "/" then root = love.filesystem.getWorkingDirectory() .. "/" .. root end
  return root .. LEGACY_FOLDER
end

-- Legacy Island's records, read only, one mounted folder per call.
local function withLegacy(callback)
  local folder, mount = legacyRoot(), "legacy-island-records"
  if not love.filesystem.mountFullPath(folder, mount, "read", true) then return callback(nil) end
  local value = callback(mount)
  love.filesystem.unmountFullPath(folder)
  return value
end

local function legacyNames()
  return withLegacy(function(mount)
    if not mount then return "" end
    local names = {}
    for _, name in ipairs(love.filesystem.getDirectoryItems(mount)) do
      names[#names + 1] = name
    end
    return table.concat(names, "\n")
  end)
end

local function legacyRead(name)
  return withLegacy(function(mount)
    if not mount then return "" end
    local text = love.filesystem.read(mount .. "/" .. name)
    return type(text) == "string" and text or ""
  end)
end

local function document(path)
  local text = love.filesystem.read(path)
  if type(text) ~= "string" then return end
  local ok, value = pcall(json.decode, text)
  if ok and type(value) == "table" then return value end
end

local function packageWrite(path, bytes)
  local folder = string.match(path, "^(.+)/[^/]+$")
  return love.filesystem.createDirectory(folder) and love.filesystem.write(path, bytes) == true
end

local function initialize()
  if initialized then return end
  initialized = true
  if not love.filesystem.getInfo(COVER, "file") then return end
  localDev = os.getenv("SHOVEY_LOCALDEV_ISLAND") == "1"
  if localDev then
    local staged = document(DESCRIPTOR)
    if staged and packageClient.matches(staged, love.filesystem.read(IMAGE)) then entry = staged end
    return
  end
  local included = love.filesystem.read("assets/paid/shovey-island.zx")
  if type(included) ~= "string" then included = nil end
  local catalog = document("apps.json")
  for _, item in ipairs(catalog and catalog.apps or {}) do
    if item.manifest == "packaging/island.json" and (item.enabled ~= false or included) then
      local candidate = document(item.manifest)
      if packageClient.valid(candidate) then entry = candidate end
      break
    end
  end
  if entry then
    unlock = unlockClient.new()
    package = packageClient.new({ shop = account.shop, read = love.filesystem.read, write = packageWrite,
      now = os.time, included = included })
  end
end

function island.available()
  initialize()
  return entry ~= nil
end

function island.open(view)
  if not island.available() then return false end
  if not app then
    local bytes
    if localDev then
      bytes = love.filesystem.read(IMAGE)
      if not packageClient.matches(entry, bytes) then return false end
    else
      if not packageClient.valid(entry) or account.owner() ~= package.owner then return false end
      bytes = packageClient.bundle(package, entry)
      if not bytes then return false end
    end
    local image = table.torecord({ luaBytes = bytes })
    local ok, opened = pcall(guest.openIslandGuest, image, read, write, sound, textInput, legacyNames, legacyRead, true)
    if not ok or not opened then return false end
    app, appOwner = opened, package and package.owner
  end
  local command = opening or "open"
  local reply = app.command(command .. " " .. locales.code() .. " " .. (muted() and "1" or "0"))
  if reply == nil or reply == "leave" then return false end
  view.island = { selector = true, book = false }
  return true
end

local function show(view, command)
  opening = command
  view:open("island")
  opening = nil
  return view.page == "island"
end

local function fail(now)
  unlock.notice, unlock.noticeUntil = "shovey_island_failed", now + 5
  openWaiting, intent = nil, nil
end

local function activate(view, command)
  if not island.available() then return end
  if localDev then return show(view, command) end
  intent = { page = view.page, command = command }
  if unlock.owned then
    if not packageClient.valid(entry) then fail(view.now); return end
    openWaiting = view.now + 30
    if not packageClient.fetch(package, entry) then fail(view.now) end
  else
    openWaiting = (unlock.remembered or command ~= "open") and view.now + 30 or nil
    unlockClient.press(unlock, view.now)
    pollAt = view.now
  end
end

function island.activate(view)
  return activate(view, "open")
end

function island.activateEditor(view, showLevels)
  return activate(view, showLevels and "edit-levels" or "edit")
end

function island.label()
  if localDev then return locales.text("shovey_play") end
  if openWaiting then return locales.text("shovey_island_opening") end
  if unlock.owned or unlock.remembered then return locales.text("shovey_play") end
  return unlockClient.label(unlock, locales.text)
end

function island.offer()
  return not localDev and unlockClient.offer(unlock) and locales.text("shovey_island_off") or nil
end

function island.notice(now)
  if localDev then return "" end
  return unlock.notice and now < unlock.noticeUntil and locales.text(unlock.notice) or ""
end

function island.pump(view)
  if not island.available() or localDev then return end
  if app then
    packageClient.sync(package)
    if appOwner ~= package.owner or appOwner ~= account.owner() or not package.authorized then
      app.close()
      app, appOwner, openWaiting, intent = nil, nil, nil, nil
      if view.page == "island" then view:back(true) end
    end
  end
  if intent and view.page ~= intent.page and view.page ~= "profile" then
    openWaiting, intent = nil, nil
  end
  local page = view.page
  local launcher = page == "title" or page == "editor" or page == "editor_home" or page == "editor_levels"
  if not launcher or view.now < pollAt then return end
  pollAt = view.now + 0.5
  local request = unlockClient.next(unlock, view.now)
  if unlockClient.answer(unlock, account.shop(request ~= "" and request or "status"), view.now) then
    if not intent or intent.command == "open" then openWaiting = nil end
    local name = unlockClient.recordName(unlock)
    if name ~= "" then unlockClient.restore(unlock, love.filesystem.read(name)) end
  end
  if unlock.owned and not unlock.saved and unlockClient.recordName(unlock) ~= "" then
    unlock.saved = love.filesystem.write(unlockClient.recordName(unlock), unlockClient.record(unlock)) == true
  end
  if package.host.included then
    packageClient.sync(package)
    unlock.owned = package.authorized
  end
  local action = unlockClient.takeAction(unlock)
  if action then
    if intent and intent.command ~= "open" then
      intent.returning, openWaiting = true, nil
    end
    view:open("profile", action == "dew" and "dew" or nil)
    return
  end
  if intent and intent.returning and unlock.owned then
    intent.returning, openWaiting = nil, view.now + 30
  end
  if not openWaiting then return end
  if view.now >= openWaiting then fail(view.now); return end
  if not unlock.owned then
    if unlock.wanted == 0 then openWaiting, intent = nil, nil end
    return
  end
  packageClient.pump(package)
  if packageClient.bundle(package, entry) then
    local command = intent and intent.command or "open"
    openWaiting, intent = nil, nil
    if not show(view, command) then fail(view.now) end
  elseif package.stage == "failed" or not packageClient.fetch(package, entry) then
    fail(view.now)
  end
end

function island.back(view)
  if not app then return false end
  return app.command("back") ~= "leave"
end

-- The guest advances and draws itself inside its frame command.
function island.update(view) end

function island.draw(view)
  if not app then return end
  local x = type(view.mouseX) == "number" and view.mouseX or -1
  local y = type(view.mouseY) == "number" and view.mouseY or -1
  app.command("frame " .. view.width .. " " .. view.height .. " " .. view.now .. " " .. x .. " " .. y)
end

function island.key(view, key)
  if not app then return true end
  -- The guest answers "leave" when a key closed its last page; the player
  -- then runs its own back path, which lands on the title.
  return app.command("key " .. key) ~= "leave"
end

function island.press(view, x, y)
  if app then app.command("press " .. x .. " " .. y) end
end

function island.release(view, x, y)
  if not app then return end
  -- A guest target such as its Back button can close the guest; route an
  -- acknowledged leave straight to the player's parent page.
  if app.command("release " .. x .. " " .. y) == "leave" then
    view:back(true)
  end
end

-- Pan and move both become the guest's move command; the guest knows its
-- own page state, so the wrapper forwards both unchanged.
function island.pan(view, dx, dy)
  if not app then return end
  local pointer = view.pointer
  local x = pointer and pointer.x or view.mouseX or -1
  local y = pointer and pointer.y or view.mouseY or -1
  app.command("move " .. x .. " " .. y .. " " .. dx .. " " .. dy)
end

function island.move(view, x, y)
  if not app then return true end
  app.command("move " .. x .. " " .. y .. " 0 0")
  return true
end

function island.textinput(view, value)
  if app then app.command("text " .. value) end
end

function island.wheel(view, y)
  if app then app.command("wheel " .. y) end
end

return island
