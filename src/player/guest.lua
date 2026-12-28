-- The real player runs in the guest; its host owns storage, input and Entity.
local broker = require("./broker")
local codec = require("../../game/editor/codec")
local resources = require("../../build/game-generated/public/resources")
local function ask(op, fields)
  fields = fields or {}; fields.op = op
  return broker.request(codec.encode(fields))
end
local function read(op, fields)
  local text = ask(op, fields)
  return text and codec.read(text)
end
local function done(op, fields) return ask(op, fields) == "ok" end
local frame = { width = 1, height = 1, focused = false, keys = {} }
local platform, leaving, opened, mode, language
local player
local background = { 0, 0, 0, 1 }
local mouseX, mouseY = 0, 0
local graphics, rawScissor, rawGetScissor, rawOrigin
local viewport, hostClip
local function clip(x, y, width, height)
  local left, top = viewport.x, viewport.y
  local right, bottom = left + viewport.width, top + viewport.height
  if hostClip then
    left, top = math.max(left, hostClip[1]), math.max(top, hostClip[2])
    right, bottom = math.min(right, hostClip[1] + hostClip[3]), math.min(bottom, hostClip[2] + hostClip[4])
  end
  if x then
    left, top = math.max(left, viewport.x + x), math.max(top, viewport.y + y)
    right, bottom = math.min(right, viewport.x + x + width), math.min(bottom, viewport.y + y + height)
  end
  rawScissor(left, top, math.max(0, right - left), math.max(0, bottom - top))
end
local function setupGraphics()
  if graphics then return end
  graphics = love.graphics
  rawScissor, rawGetScissor, rawOrigin = graphics.setScissor, graphics.getScissor, graphics.origin
  graphics.setScissor = clip
  graphics.intersectScissor = function(x, y, width, height)
    local oldX, oldY, oldWidth, oldHeight = graphics.getScissor()
    if oldX then
      local right, bottom = math.min(x + width, oldX + oldWidth), math.min(y + height, oldY + oldHeight)
      x, y = math.max(x, oldX), math.max(y, oldY)
      width, height = math.max(0, right - x), math.max(0, bottom - y)
    end
    clip(x, y, width, height)
  end
  graphics.getScissor = function()
    local x, y, width, height = rawGetScissor()
    if x then return x - viewport.x, y - viewport.y, width, height end
  end
  graphics.origin = function() rawOrigin(); graphics.translate(viewport.x, viewport.y) end
end
local function install()
  platform = assert(read("platform"), "Shovey host platform is required")
  assert(type(platform.os) == "string" and type(platform.locales) == "table", "Invalid Shovey platform")
  local newImage, newFont, newSource = love.graphics.newImage, love.graphics.newFont, love.audio.newSource
  love.graphics.newImage = function(name)
    return newImage(assert(resources.resource(name), "Missing bundled Shovey image: " .. tostring(name)))
  end
  love.graphics.newFont = function(name, size)
    if type(name) == "number" or name == nil then return newFont(name) end
    return newFont(assert(resources.resource(name), "Missing bundled Shovey font: " .. tostring(name)), size)
  end
  love.audio.newSource = function(name, kind)
    return newSource(assert(resources.resource(name), "Missing bundled Shovey sound: " .. tostring(name)), kind)
  end
  love.filesystem = {
    read = function(name)
      if name == "levels/secret.json" then return nil end
      if name == "levels/approved.boards" or string.sub(name, 1, 7) == "assets/" then return resources.text(name) end
      return ask("read", { name = name })
    end,
    write = function(name, text) return done("write", { name = name, text = text }) end,
    remove = function(name) return done("remove", { name = name }) end,
    createDirectory = function(name) return done("directory", { name = name }) end,
    isReady = function() return done("ready") end,
    isMissing = function(name) return done("missing", { name = name }) end,
    flush = function() return done("flush") end,
  }
  love.keyboard = {
    isDown = function(...)
      for _, key in ipairs({ ... }) do if frame.keys[key] then return true end end
      return false
    end,
    setTextInput = function(on) return done("text-input", { on = on }) end,
  }
  love.mouse = {
    isCursorSupported = function() return true end,
    getSystemCursor = function(name) return name end,
    setCursor = function(name) return done("cursor", { name = name or "default" }) end,
    getPosition = function() return mouseX, mouseY end,
  }
  love.window = {
    hasFocus = function() return frame.focused end,
    getSafeArea = function() return 0, 0, frame.width, frame.height end,
  }
  love.system = {
    getOS = function() return platform.os end,
    getPreferredLocales = function() return platform.locales end,
    getClipboardText = function() return ask("clipboard-read") end,
    setClipboardText = function(text) return done("clipboard-write", { text = text }) end,
  }
  love.event = { quit = function() leaving = true end }
  -- Clear only the granted game rectangle; glClear belongs to the host.
  love.graphics.setBackgroundColor = function(r, g, b, a) background = { r, g, b, a or 1 } end
  love.graphics.clear = function(r, g, b, a)
    local oldR, oldG, oldB, oldA = love.graphics.getColor()
    love.graphics.setColor(r or background[1], g or background[2], b or background[3], a or background[4])
    love.graphics.rectangle("fill", 0, 0, frame.width, frame.height)
    love.graphics.setColor(oldR, oldG, oldB, oldA)
  end
  love.graphics.getDimensions = function() return frame.width, frame.height end
  love.graphics.getWidth = function() return frame.width end
  love.graphics.getHeight = function() return frame.height end
  -- Runtime environment values are supplied by the embedding host, never inherited.
  os.getenv = function() return nil end
  local entity = {}
  for _, name in ipairs({ "records", "levelRecords", "dew", "gameShop", "leaderboard", "completions", "publications" }) do
    entity[name] = function(text) return ask("entity", { method = name, text = text }) end
  end
  entity.pumpAccounts = function() done("entity-pump") end
  -- The host keeps the dialog alive. Send changes alongside the existing frame
  -- instead of trying to serialize a guest function or remounting the view.
  local readAwards, lastAwards
  entity.profileView = function(options)
    readAwards, lastAwards = options.achievements.read, nil
    options.achievements.read = nil
    return options
  end
  local ui = { open = function(options)
    assert(done("profile", { method = "open", text = codec.encode(options()) }), "Cannot open Entity profile")
  end }
  for _, name in ipairs({ "close", "isOpen", "draw", "mousepressed", "mousereleased", "mousemoved", "wheelmoved", "keypressed", "textinput", "back" }) do
    ui[name] = function(...)
      local args = { ... }
      -- Entity paints in host window coordinates and receives host pointers.
      if name == "draw" or name == "mousepressed" or name == "mousereleased" or name == "mousemoved" then
        args[1], args[2] = args[1] + viewport.x, args[2] + viewport.y
      end
      local request = { method = name, args = args }
      if name == "draw" and readAwards then
        local current = readAwards()
        if current ~= lastAwards then request.awards, lastAwards = current, current end
      end
      return done("profile", request)
    end
  end
  player = require("../../game/player")
  player:installEntity(entity, ui, {
    migrate = function() return done("migrate") end,
    alarms = function(text) return ask("alarms", { text = text }) end,
  })
  player.leaveHost = function() leaving = true end
end
local function enterEditor()
  if mode == "editor" and player.loaded and not player.hostRoot then
    player:open("editor"); player.hostRoot, player.history = "editor", {}
  end
end
local function validFrame(value)
  return type(value.width) == "number" and value.width >= 1 and value.width <= 32768 and
    type(value.height) == "number" and value.height >= 1 and value.height <= 32768 and
    type(value.dt) == "number" and value.dt >= 0 and value.dt <= 1
end
local command
local function dispatch(text, editor)
  local value = codec.read(text)
  if not value or type(value.op) ~= "string" then return nil end
  if value.op == "locale" and type(value.text) == "string" then
    language = value.text
    if player then require("../../game/i18n/locales").select(language) end
    return "ok"
  end
  if value.op == "frame-host" then value = read("frame"); if not value then return nil end; value.op = "frame" end
  if not opened and (value.op == "open" or value.op == "frame") then
    if not validFrame(value) or value.width ~= viewport.width or value.height ~= viewport.height then return nil end
    frame.width, frame.height, frame.focused = value.width, value.height, value.focused == true
    install(); mode, opened, leaving = editor and "editor" or "classic", true, false
    if editor then player:installEditor(require("../../game/editor/editor_view")) end
    player.load(); enterEditor()
    if language then require("../../game/i18n/locales").select(language) end
  end
  if value.op == "open" then return opened and "ok" or nil end
  if not opened then return nil end
  if value.op == "close" then
    player:cancelPointer(); done("profile", { method = "close", args = {} }); done("text-input", { on = false })
    leaving = true
  elseif value.op == "frame" then
    if not validFrame(value) or value.width ~= viewport.width or value.height ~= viewport.height then return nil end
    frame.width, frame.height, frame.focused = value.width, value.height, value.focused == true
    frame.keys = {}
    for _, key in ipairs(value.keys or {}) do if type(key) == "string" then frame.keys[key] = true end end
    if type(value.x) == "number" and type(value.y) == "number" then mouseX, mouseY = value.x, value.y end
    for _, event in ipairs(value.events or {}) do
      if type(event) == "table" and (event.op == "key" or event.op == "key-up" or event.op == "press" or event.op == "release" or event.op == "move" or event.op == "wheel" or event.op == "text" or event.op == "composition") then command(codec.encode(event), editor) end
    end
    love.update(value.dt); enterEditor(); love.graphics.clear(); love.draw()
  elseif value.op == "back" then
    if player.page == "title" then leaving = true else player:back() end
  elseif value.op == "save" then
    return player:saveCheckpoint() and "ok" or nil
  elseif value.op == "key" and type(value.key) == "string" then
    frame.keys[value.key] = true; love.keypressed(value.key)
  elseif value.op == "key-up" and type(value.key) == "string" then frame.keys[value.key] = nil
  elseif value.op == "text" and type(value.text) == "string" then love.textinput(value.text)
  elseif value.op == "composition" and type(value.text) == "string" then love.textedited(value.text)
  elseif value.op == "press" or value.op == "release" or value.op == "move" then
    if type(value.x) ~= "number" or type(value.y) ~= "number" then return nil end
    local dx, dy = value.x - mouseX, value.y - mouseY
    mouseX, mouseY = value.x, value.y
    if value.op == "press" then love.mousepressed(mouseX, mouseY, 1, value.touch == true)
    elseif value.op == "release" then love.mousereleased(mouseX, mouseY, 1, value.touch == true, 1)
    else love.mousemoved(mouseX, mouseY, dx, dy, value.touch == true) end
  elseif value.op == "wheel" and type(value.x) == "number" and type(value.y) == "number" then love.wheelmoved(value.x, value.y)
  else return nil end
  return leaving and "leave" or "ok"
end
command = function(text, editor)
  local value = codec.read(text)
  if value and value.op == "locale" then return dispatch(text, editor) end
  local area = read("viewport")
  if not area or type(area.x) ~= "number" or type(area.y) ~= "number" or
    type(area.width) ~= "number" or area.width <= 0 or type(area.height) ~= "number" or area.height <= 0 then return nil end
  local previousViewport, previousClip = viewport, hostClip
  viewport = area
  setupGraphics()
  local x, y, width, height = rawGetScissor()
  hostClip = x and { x, y, width, height } or nil
  graphics.push("all")
  graphics.origin()
  clip()
  graphics.setColor(1, 1, 1, 1)
  local ok, reply = pcall(dispatch, text, editor)
  graphics.pop()
  viewport, hostClip = previousViewport, previousClip
  if not ok then error(reply) end
  return reply
end
return command
