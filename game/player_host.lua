-- Native Love hosts lend the opened game one save directory and their selected
-- Entity account. The caller owns migration and the input/viewport snapshot.
local entity = require("waozi/entity/hosted")
local ui = require("ziran/love/ui")
local openView = require("./profile/open_view")
local alarms = require("ziran/host").service("alarms")
local codec = require("./editor/codec")
local methods = { records = true, levelRecords = true, dew = true, gameShop = true,
  leaderboard = true, completions = true, publications = true }
local profileMethods = { close = true, isOpen = true, draw = true, mousepressed = true,
  mousereleased = true, mousemoved = true, wheelmoved = true, keypressed = true, textinput = true, back = true }
local host = {}
function host.create(frame, directory, migrate)
  assert(type(frame) == "function" and type(migrate) == "function", "Shovey frame and migration callbacks are required")
  assert(type(directory) == "string" and directory ~= "" and not string.find(directory, "[^%w_-]"), "A Shovey save namespace is required")
  assert(love.filesystem.createDirectory(directory), "Cannot create Shovey save namespace")
  local awards = ""
  local function name(path) return directory .. "/" .. path end
  return {
    frame = frame,
    platform = function() return { os = love.system.getOS(), locales = love.system.getPreferredLocales() } end,
    read = function(path) return love.filesystem.read(name(path)) end,
    write = function(path, text) return love.filesystem.write(name(path), text) end,
    remove = function(path) return love.filesystem.remove(name(path)) end,
    directory = function(path) return love.filesystem.createDirectory(name(path)) end,
    ready = love.filesystem.isReady,
    missing = function(path) return love.filesystem.isMissing(name(path)) end,
    flush = love.filesystem.flush,
    migrate = migrate,
    entity = function(method, request)
      if methods[method] then return entity[method](request) end
    end,
    pumpAccounts = entity.pumpAccounts,
    profile = function(request)
      local value = codec.read(request)
      if not value then return nil end
      if value.method == "open" then
        local options = type(value.text) == "string" and codec.read(value.text)
        if not options then return nil end
        awards = ""
        if options.achievements then options.achievements.read = function() return awards end end
        openView(ui, entity, options)
        return "ok"
      end
      if not profileMethods[value.method] or type(value.args) ~= "table" then return nil end
      if value.method == "draw" and type(value.awards) == "string" then awards = value.awards end
      local result = ui[value.method](unpack(value.args))
      return (result == nil or result == true) and "ok" or nil
    end,
    clipboardRead = love.system.getClipboardText,
    clipboardWrite = function(text) love.system.setClipboardText(text); return true end,
    textInput = function(on) love.keyboard.setTextInput(on); return true end,
    cursor = function(cursor)
      if love.mouse.isCursorSupported() then
        love.mouse.setCursor(cursor == "hand" and love.mouse.getSystemCursor("hand") or nil)
      end
      return true
    end,
    alarms = alarms,
  }
end
return host
