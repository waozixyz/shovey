local model = require("./model")
local palette = require("./palette")
local host = require("./host")
local driver = require("./driver")
local data = require("../levels/authoring")
local rules = require("../../game/puzzle/rules")
local board = require("../../game/play/shovey_board")
local effects = require("../../game/play/board_effects")
local controls = require("../../game/play/controls")
local atlas = require("../../game/ui/sprite_atlas")
local theme = require("../../game/ui/shovey_theme")
local locales = require("../../game/i18n/locales")
local map = require("../../game/map/world_map_view")
local secret = require("../../game/map/secret_travel")
local app = {}
local function mapPlace(level)
  if level == 1003 then return 178 end
  if level == 1001 then return 176 end
  if level == 1002 then return 177 end
  return level
end
local function mapLevel(place)
  if place == 178 then return 1003 end
  if place == 176 then return 1001 end
  if place == 177 then return 1002 end
  return place
end

local function rootDirectory()
  local function usable(root)
    return data.read(root .. "/assets/shovey/sprites/atlas.json") and
      (data.read(root .. "/levels/classic.json") or data.read(root .. "/levels/approved.json"))
  end
  local root = os.getenv("SHOVEY_EDITOR_ROOT") or love.filesystem.getWorkingDirectory()
  if usable(root) then return root end
  root = host.exePath()
  while root and root ~= "" do
    root = string.match(root, "^(.*)/[^/]+$")
    if root and usable(root) then return root end
  end
  error("Shovey editor could not locate its artwork and levels")
end

local function arguments()
  local args = {}
  local text = data.read("/proc/self/cmdline") or ""
  for word in string.gmatch(text, "[^%z]+") do args[#args + 1] = word end
  return args
end

local function button(view, label, x, y, width, action, selected, height)
  height = height or 32
  theme.box(x, y, width, height, selected and theme.selected or theme.base, theme.border, 6)
  theme.text(label, x + 4, y, width - 8, height, 14, "center",
    selected and theme.selectedText or (action and theme.textColor or 0x918979), true)
  driver.control(view, label, x, y, width, height, action ~= nil, selected)
  if action then theme.hit(view, x, y, width, height, action, 6, label) end
end

local function color(state, place)
  local hex = state.boards[place]
  if state.approved[place] or state.published[place] then
    if not state.serverConfigured then return 0x9f6fd1 end
    if not state.serverVerified then return 0x909494 end
    if state.published[place] == hex then return 0x9f6fd1 end
    return 0xda84a7
  end
  return 0x48504e
end

local function preview(hex)
  local source = assert(data.readBoard(hex))
  local game = { player = -1, direction = 1, powers = 0, keys = 0, won = false, lost = false,
    ground = {}, objects = {}, tiles = source.tiles, decorations = source.decorations, light_from = {} }
  for at = 0, 239 do
    local kind = source.ground[at]
    game.ground[at], game.objects[at], game.light_from[at] = 0, 0, 4
    if kind == 10 then game.player = at
    elseif rules.ShoveyMovable(kind) then game.objects[at] = kind
    else game.ground[at] = kind end
  end
  return game
end

local function drawBoard(view, hex, game, x, y, width, height, highlight)
  local state = view.state
  local grid = board.layout(x, y, width, height, view.landscape, true)
  if not game then
    if view.cachedHex ~= hex or view.cachedWide ~= view.landscape then
      view.cachedHex, view.cachedWide = hex, view.landscape
      view.cachedGame = preview(hex)
      view.cachedLayers = board.layers(view.cachedGame, 0, view.landscape)
    end
    game = view.cachedGame
  end
  local layers = game == view.cachedGame and view.cachedLayers or board.layers(game, state.now, view.landscape)
  local animation = game == state.play and state.playEffects or nil
  board.draw(view.sheet, game, grid, layers, 0, true, state.now, nil,
    effects.playerPose(animation, game.player, state.now), effects.glides(animation, state.now))
  effects.draw(view.sheet, grid, animation, game, state.now)
  if state.current == 178 then
    local left, top = board.cellPosition(grid, secret.CHEST_CELL)
    atlas.draw(view.sheet, "chest-closed", view.landscape, left, top, grid.cell, grid.cell)
  end
  if highlight then
    local other = data.readBoard(highlight)
    local own = data.readBoard(hex)
    for at = 0, 239 do
      if own.ground[at] ~= other.ground[at] or own.tiles[at] ~= other.tiles[at] or
        own.decorations[at] ~= other.decorations[at] then
        local px, py = board.cellPosition(grid, at)
        theme.box(px, py, grid.cell, grid.cell, 0xffaf55, nil, nil, 0.27)
      end
    end
  end
  return grid
end

local function open(view, place)
  if not view.state.resetHex or place ~= view.state.current or view.state.pending then view.state:open(place) end
  view.selector, view.grid, view.cachedHex = false, nil, nil
end

local function selector(view)
  local state = view.state
  if view.selectorMap then
    view.campaign, view.game = { count = 175 }, { level = math.min(175, state.current) }
    view.progress = view.progress or { unlocked = 175, completed = {}, route = {}, choices = {} }
    for number = 1, 175 do view.progress.completed[number] = true end
    view.mapLevel = view.mapLevel or math.min(175, state.current)
    view.mapRooms = state.admin and {} or { 1003, 1001, 1002 }
    map.draw(view)
    driver.region(view, "map-viewport", 0, 56, view.width, view.height - 168)
    theme.box(0, 0, view.width, 56, theme.base, theme.border)
    button(view, "Back", 8, 8, 72, function() view.selector = false end)
    button(view, "Levels", view.width - 88, 8, 80, function() view.selectorMap = false end)
    local top = view.height - 112
    theme.box(0, top, view.width, 112, theme.base, theme.border)
    theme.text("Classic " .. state:placeName(mapPlace(view.mapLevel)), 16, top + 2, view.width - 32, 32, 20)
    button(view, "Edit", (view.width - 160) / 2, top + 42, 160, function() open(view, mapPlace(view.mapLevel)) end, true, 50)
    return
  end
  theme.text("Classic", 16, 4, 200, 40, 22, "left")
  button(view, "Back", view.width - 168, 8, 72, function() view.selector = false end)
  button(view, "Map", view.width - 88, 8, 80, function()
    view.selectorMap, view.mapLevel, view.mapWidth = true, math.min(175, state.current), nil
  end)
  theme.text(state.serverConfigured and not state.serverVerified and "Server unverified" or "Purple: synced. Pink: changed.",
    16, 46, view.width - 32, 28, 14, "left")
  local columns = math.max(5, math.floor(view.width / 95))
  local rows = math.ceil(state.count / columns)
  local width = (view.width - 20) / columns
  local height = math.max(32, math.min(65, (view.height - 90) / rows))
  for slot = 1, state.count do
    local place = state:place(slot)
    local x, y = 10 + (slot - 1) % columns * width, 82 + math.floor((slot - 1) / columns) * height
    local label = state:placeName(place)
    local original = state.originals[place]
    if original then
      local changes = 0
      for at = 1, 480 do if string.byte(original, at) ~= string.byte(state.boards[place], at) then changes = changes + 1 end end
      label = label .. " · " .. math.floor(changes * 100 / 480) .. "%"
    end
    theme.box(x, y, width - 4, height - 4, color(state, place), place == state.current and theme.selected or theme.border, 6)
    theme.text(label, x + 2, y, width - 8, height - 4, 14)
    driver.control(view, label, x, y, width - 4, height - 4, true, place == state.current, "level-" .. place)
    theme.hit(view, x, y, width - 4, height - 4, function() open(view, place) end, 6, "level-" .. place)
  end
end

local function drawPalette(view, x, y, width, height)
  for tab = 1, 2 do
    button(view, tab == 1 and "Tiles" or "Objects", x + (tab - 1) * width / 2, y, width / 2 - 4, function()
      view.tab, view.paletteScroll = tab, 0
      view.brush = tab == 1 and 256 or 0
    end, view.tab == tab)
  end
  y, height = y + 40, height - 40
  local entries = palette.tabs[view.tab]
  local cellWidth, cellHeight = width / 3, 90
  view.paletteMax = math.max(0, math.ceil(#entries / 3) * cellHeight - height)
  theme.clip(view, x, y, width, height)
  for index, entry in ipairs(entries) do
    local top = y + math.floor((index - 1) / 3) * cellHeight - view.paletteScroll
    local left = x + (index - 1) % 3 * cellWidth
    if top + cellHeight > y and top < y + height then
      local chosen = view.brush == entry.brush
      theme.box(left, top, cellWidth - 4, cellHeight - 4, chosen and theme.selected or theme.base, theme.border, 6)
      if entry.kind ~= 0 or view.tab == 1 then
        local name = entry.kind == 10 and "player-up" or "tile-" .. entry.kind
        local size = math.min(54, cellWidth - 12)
        theme.art("assets/shovey/sprites/" .. name .. ".png", left + (cellWidth - size) / 2, top + 4, size, size)
      end
      theme.text(entry.name, left + 2, top + 56, cellWidth - 8, 28, 12, "center", chosen and theme.selectedText or theme.textColor, true)
      driver.control(view, entry.name, left, top, cellWidth - 4, cellHeight - 4, true, chosen, "palette-" .. entry.brush)
      theme.hit(view, left, top, cellWidth - 4, cellHeight - 4, function() view.brush = entry.brush end, 6, "palette-" .. entry.brush)
    end
  end
  theme.unclip(view)
end

local function toolbar(view)
  local state = view.state
  button(view, "Classic " .. state:placeName(state.current), 8, 6, 136, function()
    state:stopPlay()
    view.selector, view.selectorMap = true, true
    view.mapLevel, view.mapWidth = mapLevel(state.current), nil
    state:loadApprovals()
    if state.serverConfigured then state:action("server") end
  end)
  local x = 152
  local function tool(label, action, width, selected)
    width = width or 64
    button(view, label, x, 6, width, action, selected)
    x = x + width + 5
  end
  tool("Previous", function() open(view, state:place(state:slot(state.current) - 1)) end, 72)
  tool("Next", function() open(view, state:place(state:slot(state.current) + 1)) end)
  tool(state.play and "Edit" or "Play", function() if state.play then state:stopPlay() else state:startPlay(true) end end)
  tool("Check", function() state:startCheck() end)
  tool("Watch", state:proven() and function() state:startPlay(false, true) end or nil)
  tool("Undo", function() if state.play then state:undoPlay() else state:historyStep(false) end end)
  tool("Save", state:proven() and function() state.saveFailed = nil; state:save() end or nil)
  tool("Waiting", function() open(view, state:nextWaiting()) end, 72)
  tool("Rotate", function()
    view.landscape = not view.landscape
    state:write("backup/editor-drafts/orientation", view.landscape and "landscape" or "portrait")
  end)
  local y = 44
  x = 8
  local function review(label, action, width, selected)
    width = width or 88
    button(view, label, x, y, width, action, selected, 30)
    x = x + width + 5
  end
  review("Redo", not state.play and function() state:historyStep(true) end or nil, 64)
  review("Reset", not state.play and function() state:reset() end or nil, 64)
  review("GLM", not state.play and not state:actionBusy() and function() view.glmMenu = not view.glmMenu end or nil, 64)
  local repair = state.check and (state.check.state == "none" or state.check.state == "invalid") and not state:proven()
  if not state.play and repair then
    review("Fix it", not state:actionBusy() and function() state:action("fix") end or nil, 64)
  else
    x = x + 69
  end
  local update = state:needsUpdate()
  review(update and "Update" or "Approve", (update and state:updateAvailable() or not update and state:approvalAvailable()) and function()
    state:action(update and "update" or "approve")
  end or nil)
  review("Cancel approval", not state.play and state.current <= 175 and state.approved[state.current] and
    state.published[state.current] ~= state.approved[state.current] and function() state:action("cancel") end or nil, 126)
  review("Differences", not state.play and state.published[state.current] and function() state.diff = not state.diff end or nil,
    100, state.diff)
  review("Update all", not state.play and state.serverConfigured and function() state:action("update-all") end or nil, 96)
  if not state.admin and state:read("tools/editor/private-island/open-island-editor.sh") then
    review("Island", function() state:command("sh tools/editor/private-island/open-island-editor.sh", true) end, 64)
  end
end

local function status(view)
  local state = view.state
  local check = state.check
  local proof = state:proven() and "Winnable · " .. #state.route .. " actions" or
    check and ({ running = "Checking…", invalid = "Add one Shovey", none = "No route found", error = "Check failed" })[check.state] or "Waiting to check"
  if state.play then
    local playing = (state.play.won and "Won" or state.play.lost and "Restart to try again" or "Playing") .. " · " .. #state.playRoute .. " actions"
    proof = state:proven() and not state.play.won and playing .. " · " .. proof or playing
  end
  if state.pending then proof = "New version ready · Edit to view" end
  local publication = state.publication[state.current]
  local message = state.actionMessage or (publication and (publication.step or publication.state)) or
    state:read("backup/editor-drafts/publish-status") or ""
  view.statusText = proof .. (message ~= "" and " · " .. message or "")
  theme.text(view.statusText, 12, 78, view.width - 24, 26, 14, "left", nil, true)
end

function app.install(admin)
  local view = { targets = {}, now = 0, landscape = true, tab = 1, brush = 256, paletteScroll = 0 }
  function view:back() self.selector = false end
  function view:open() self.selectorMap = false end
  function view:play(number) open(self, number) end
  function view:mapActivate(number) open(self, mapPlace(number)) end
  local args = arguments()
  local checkFile, export, start, auto = nil, nil, nil, true
  for at, word in ipairs(args) do
    if word == "--check-file" then checkFile = args[at + 1] end
    if word == "--export-boards" then export = args[at + 1] end
    if word == "--no-auto-publish" then auto = false end
    if word == "29a" then start = 178
    elseif word == "175a" then start = 176
    elseif word == "175b" then start = 177
    elseif string.match(word, "^%d+$") then start = tonumber(word) end
  end
  -- These file operations finish before the native window loop starts.
  if checkFile then
    local root = rootDirectory()
    local ok = data.exec("python3 " .. data.quote(root .. "/scripts/editor_store.py") .. " check-file --text " .. data.quote(checkFile))
    os.exit(ok and 0 or 1)
  end
  if export then
    local state = model:new(rootDirectory(), admin, false)
    local boards = {}
    for place = 1, state.count do
      boards[place] = { place = place, number = state:levelNumber(place), in_game = state:inGame(place), hex = state.boards[place] }
    end
    assert(data.write(export, data.json({ boards = boards })))
    os.exit(0)
  end
  view.load = function()
    love.window.setTitle("Shovey level editor")
    love.window.setMode(1500, 1000, { resizable = true })
    love.filesystem.setIdentity("shovey.developer-editor")
    local root = rootDirectory()
    view.state = model:new(root, admin, auto)
    local state = view.state
    assert(love.filesystem.mountFullPath(root, "", "read", true), "Cannot open editor artwork")
    locales.load()
    view.sheet = atlas.load()
    view.landscape = state:read("backup/editor-drafts/orientation") ~= "portrait"
    open(view, start or tonumber(state:read("backup/editor-drafts/place")) or 1)
  end
  love.update = function(dt)
    local state = view.state
    state:update(dt)
    view.now = state.now
  end
  love.draw = function()
    view.width, view.height = love.graphics.getDimensions()
    view.targets = {}
    driver.begin(view)
    love.graphics.clear(0.96, 0.93, 0.86, 1)
    if view.selector then selector(view); driver.pump(view); return end
    local state = view.state
    toolbar(view)
    status(view)
    local paletteWidth = math.min(360, view.width * 0.27)
    local width, height = view.width - paletteWidth - 28, view.height - 136
    local top = 130
    if state.diff and state.published[state.current] then
      theme.text("Server version · Diff " .. state:differenceCount(), 8, 102, width, 24, 14)
      drawBoard(view, state.published[state.current], preview(state.published[state.current]), 8, top, width, height / 2 - 18, state:hex())
      top, height = top + height / 2 + 10, height / 2 - 10
    end
    theme.text(state.play and "New level: playing" or "New level: editing", 8, top - 26, width, 24, 14)
    view.grid = drawBoard(view, state:hex(), state.play, 8, top, width, height,
      state.diff and state.published[state.current] or nil)
    driver.region(view, "editor-board", view.grid.x, view.grid.y, view.grid.columns * view.grid.cell, view.grid.rows * view.grid.cell)
    drawPalette(view, view.width - paletteWidth - 8, 112, paletteWidth, view.height - 120)
    if view.glmMenu then
      for index, item in ipairs({ { "Modify", "glm" }, { "Redesign", "glm-redesign" }, { "Prettify", "glm-prettify" } }) do
        button(view, item[1], 146, 78 + index * 34, 122, function() view.glmMenu = false; state:action(item[2]) end)
      end
    end
    driver.pump(view)
  end
  local function paint(x, y)
    local state = view.state
    local at = board.cellAt(view.grid, x, y)
    if at < 0 or at == view.strokeAt then return end
    view.strokeAt = at
    if view.picking then
      view.brush = state:pick(at, view.tab)
    else
      local brush = view.erase and (view.tab == 1 and 256 or 0) or view.brush
      if state:paint(at, brush, view.tab, not view.strokeChanged) then view.strokeChanged = true end
    end
  end
  love.mousepressed = function(x, y, which)
    if which ~= 1 and which ~= 2 then return end
    local target = theme.targetAt(view, x, y)
    if target and which == 1 then view.pressedTarget = target; return end
    if view.selector and view.selectorMap then view.pan = { x = x, y = y }; return end
    if not view.selector and view.grid and not view.state.play and board.cellAt(view.grid, x, y) >= 0 then
      view.state.stroke, view.strokeAt, view.strokeChanged = true, -1, false
      view.erase = which == 2
      view.picking = love.keyboard.isDown("lalt", "ralt", "lshift", "rshift")
      paint(x, y)
    end
  end
  love.mousemoved = function(x, y)
    if view.state.stroke then paint(x, y) end
    if view.pan then map.pan(view, x - view.pan.x, y - view.pan.y); view.pan.x, view.pan.y = x, y end
  end
  love.mousereleased = function(x, y)
    local target = theme.targetAt(view, x, y)
    local pressed = view.pressedTarget
    view.state.stroke, view.pressedTarget, view.pan = nil, nil, nil
    if pressed and theme.sameTarget(pressed, target) then pressed.action() end
  end
  love.wheelmoved = function(_, dy)
    if view.selector and view.selectorMap then map.wheel(view, 0, dy, love.mouse.getX())
    else view.paletteScroll = math.max(0, math.min(view.paletteMax or 0, view.paletteScroll - dy * 80)) end
  end
  love.keypressed = function(key)
    local state = view.state
    if key == "escape" then view.selector, view.glmMenu = false, false; if state.play then state:stopPlay() end; return end
    if view.selector then
      if view.selectorMap then
        if key == "home" then view.mapLevel, view.mapWidth = 1, nil
        elseif key == "end" then view.mapLevel, view.mapWidth = 175, nil
        elseif key == "n" or key == "p" then
          local slot = state:slot(mapPlace(view.mapLevel)) + (key == "n" and 1 or -1)
          view.mapLevel, view.mapWidth = mapLevel(state:place(slot)), nil
        else map.key(view, key) end
      elseif key == "return" then view.selector = false end
      return
    end
    local ctrl = love.keyboard.isDown("lctrl", "rctrl")
    if ctrl and key == "s" then state.saveFailed = nil; state:save()
    elseif ctrl and key == "y" then state:historyStep(true)
    elseif key == "tab" then if state.play then state:stopPlay() else state:startPlay(true) end
    elseif state.play and not state.watch then
      local direction = controls.GameKeyDirection(key, view.landscape)
      if direction >= 0 then state:playAct(tostring(direction))
      elseif key == "space" then state:playAct("f")
      elseif key == "z" or key == "backspace" then state:undoPlay()
      elseif key == "r" then state:startPlay(false) end
    elseif key == "z" then state:historyStep(love.keyboard.isDown("lshift", "rshift"))
    elseif key == "n" then open(view, state:place(state:slot(state.current) + 1))
    elseif key == "p" then open(view, state:place(state:slot(state.current) - 1))
    elseif key == "u" then open(view, state:nextWaiting())
    elseif key == "c" then state:startCheck() end
  end
  love.quit = function() if view.state then view.state:close() end end
  return view
end

return app
