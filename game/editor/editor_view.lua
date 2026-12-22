local edit = require("./edit")
local drafts = require("./account_drafts")
local field = require("./field")
local fieldView = require("./field_view")
local selection = require("./text_selection")
local public = require("./public_pages")
local palette = require("./palette")
local rules = require("../puzzle/rules")
local board = require("../play/shovey_board")
local effects = require("../play/board_effects")
local controls = require("../play/controls")
local replay = require("../puzzle/level_replay")
local solver = require("../solver/solver")
local atlas = require("../ui/sprite_atlas")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local play = require("../play/shovey_view")
local editor = {}
local coverArt = "assets/player/shovey-"
local icons = "assets/shovey/controls/"

local function say(key, number)
  return (string.gsub(text(key), "{n}", tostring(number)))
end

local function name(draft)
  if draft.name ~= "" then return draft.name end
  if draft.from > 0 then return say("editor_copy_of", draft.from) end
  return say("editor_custom_level", draft.id)
end

local function note(view, key)
  view.editor.notice, view.editor.noticeUntil = text(key), view.now + 3
end

local function button(view, x, y, width, height, label, action, selected, id)
  theme.box(x, y, width, height, selected and theme.selected or theme.base, theme.border, 9)
  theme.text(label, x + 6, y, width - 12, height, 16, "center",
    selected and theme.selectedText or (action and theme.textColor or theme.disabled), true)
  if action then theme.hit(view, x, y, width, height, action, 9, id or label) end
end

function editor.open(view)
  view.editor = { catalog = drafts.load(), brush = 0, tiles = true }
  if not view.editor.catalog then note(view, "editor_unreadable") end
end

local function openBoard(view, source, draft, from, route)
  local state = view.editor
  state.board, state.draft, state.from = source, draft, from
  state.route, state.undo = route or "", {}
  state.preview, state.layers, state.nameFocus, state.deleteArmed = nil, nil, false, false
  state.search, state.check, state.checkAt = nil, nil, view.now
  view:open("editor_edit")
end

local function create(view)
  local state = view.editor
  local newBoard = edit.new()
  local draft = state.catalog and drafts.add(state.catalog, 0, newBoard)
  if draft then
    openBoard(view, newBoard, draft, 0)
  else
    note(view, "editor_full")
  end
end

function editor.home(view)
  local width, height = view.width, view.height
  theme.header(view, 56, text("editor_new_level"), function() view:back() end)
  local areaWidth, areaHeight = width - 32, height - 136
  local island = view.islandApp and view.islandApp.available() and view.islandApp
  local columns, rows = island and width >= 720 and 2 or 1, island and width < 720 and 2 or 1
  local cardWidth = math.min(640, (areaWidth - (columns - 1) * 12) / columns)
  local cardHeight = math.min((areaHeight - (rows - 1) * 12) / rows, cardWidth * 1.5)
  local left = (width - cardWidth * columns - (columns - 1) * 12) / 2
  local top = 64 + (areaHeight - cardHeight * rows - (rows - 1) * 12) / 2
  for index = 1, island and 2 or 1 do
    local x = left + (index - 1) % columns * (cardWidth + 12)
    local y = top + math.floor((index - 1) / columns) * (cardHeight + 12)
    local art = index == 1 and coverArt or "assets/player/shovey-island-"
    local action
    if index == 1 then
      if drafts.ready() and view.editor.catalog then action = function() create(view) end end
    else
      action = function() island.activateEditor(view) end
    end
    theme.clip(view, x, y, cardWidth, cardHeight)
    theme.art(art .. (cardHeight > cardWidth and "portrait.jpg" or "landscape.jpg"), x, y, cardWidth, cardHeight, true)
    local logo = math.min(320, cardWidth * 0.56)
    theme.art(art .. "logo.png", x + (cardWidth - logo) / 2, y + cardHeight * 0.06, logo, math.min(cardHeight * 0.36, logo * 0.64))
    if action then theme.hit(view, x, y, cardWidth, cardHeight, action) end
    button(view, x + 12, y + cardHeight - 56, cardWidth - 24, 44,
      index == 1 and text("editor_classic") or island.label(), action)
    if index == 2 then
      local offer, notice = island.offer(), island.notice(view.now)
      if offer then theme.text(offer, x + 12, y + cardHeight - 92, cardWidth - 24, 28, 15, "center", 0xffffff) end
      if notice ~= "" then theme.text(notice, x + 12, y + 48, cardWidth - 24, 64, 15, "center", 0xffffff) end
    end
    theme.unclip(view)
  end
  button(view, 16, height - 60, width - 32, 48, text("editor_levels"), function() view:open("editor_levels") end)
  if view.editor.notice and view.now < view.editor.noticeUntil then
    theme.text(view.editor.notice, 16, height - 110, width - 32, 40, 16)
  end
end

function editor.list(view)
  local width, height = view.width, view.height
  local state = view.editor
  theme.header(view, 56, text("editor_your_levels"), function() view:back() end)
  if not state.catalog or not drafts.ready() then
    theme.text(text(drafts.error() or "editor_share_waiting"), 16, 80, width - 32, 40, 16)
    return
  end
  local columns = math.max(2, math.floor((width - 32) / 160))
  local cell = (width - 32 - (columns - 1) * 8) / columns
  local foot = height - 112
  local area = foot - 64
  local count = #state.catalog.levels
  local island = view.islandApp and view.islandApp.available() and view.islandApp
  local islandNotice = island and island.notice(view.now) or ""
  local islandHeight = (island and 64 or 0) + (islandNotice ~= "" and 44 or 0)
  view.scrollMax = math.max(0, 100 + islandHeight + math.ceil(count / columns) * 72 - area)
  local y = 56 - view.scroll
  theme.scrollClip(view, 16, 56, width - 32, area)
  button(view, 16, y, width - 32, 56, text("editor_new_level"), function() view:open("editor") end, true)
  if island then
    button(view, 16, y + 64, width - 32, 56, text("editor_island") .. " · " .. island.label(), function() island.activateEditor(view, true) end)
    if islandNotice ~= "" then
      theme.text(islandNotice, 16, y + 124, width - 32, 40, 15, "center")
    end
    y = y + islandHeight
  end
  theme.text(text("editor_classic"), 16, y + 64, width - 32, 36, 18, "left")
  y = y + 100
  for index, draft in ipairs(state.catalog.levels) do
    local left = 16 + (index - 1) % columns * (cell + 8)
    local top = y + math.floor((index - 1) / columns) * 72
    if top + 64 >= 56 and top < foot then
      theme.box(left, top, cell, 64, theme.base, theme.border, 10)
      theme.text(name(draft), left + 8, top + 4, cell - 16, 28, 16, "left", nil, true)
      local status = draft.proof == "-" and "editor_not_proven" or (draft.completed and "editor_completed" or "editor_proven")
      theme.text(text(status), left + 8, top + 32, cell - 16, 24, 13, "left", nil, true)
      theme.hit(view, left, top, cell, 64, function()
        local source, route = drafts.loadLevel(draft)
        if source then openBoard(view, source, draft, draft.from, route) else note(view, "editor_unreadable") end
      end)
    end
  end
  theme.unclip(view)
  button(view, 16, foot, width - 32, 48, text("editor_export"), function()
    state.export, state.exportCount = drafts.export(state.catalog, name)
    state.exportSelection = field.new(state.export, #state.export)
    state.notice = nil
    view:open("editor_export")
  end)
  local third = (width - 44) / 3
  button(view, 16, foot + 54, third, 44, text("editor_publish"), function() public.open(view, "collections") end)
  button(view, 22 + third, foot + 54, third, 44, text("editor_explore"), function() public.open(view, "explore") end)
  button(view, 28 + third * 2, foot + 54, third, 44, text("editor_import"), function() public.open(view, "import") end)
  if state.notice and view.now < state.noticeUntil then
    theme.text(state.notice, 16, foot - 44, width - 32, 36, 16)
  end
end

local function changed(view)
  local state, draft = view.editor, view.editor.draft
  state.preview, state.layers = nil, nil
  if draft then
    if not drafts.saveLevel(draft, state.board, "") then
      note(view, "shovey_save_failed")
      return
    end
    draft.proof, draft.completed, state.route = "-", false, ""
    state.search, state.check, state.checkAt = nil, nil, view.now + 0.6
    state.deleteArmed = false
    if not drafts.saveIndex(state.catalog) then note(view, "shovey_save_failed") end
  end
end

function editor.check(view)
  local state, draft = view.editor, view.editor.draft
  if not draft or draft.proof ~= "-" or state.stroke or state.check or view.now < state.checkAt then return end
  if not state.search then
    local game = {}
    if not rules.ShoveyLoadData(game, 0, edit.hex(state.board)) then
      state.check = "editor_never"
      return
    end
    state.search = solver.start(game, 3000)
  end
  local search = state.search
  solver.step(search, 8)
  if search.status == "running" then return end
  state.search = nil
  if search.status == "won" and #search.route <= drafts.MAX_ROUTE then
    if drafts.saveLevel(draft, state.board, search.route) then
      state.route, draft.proof = search.route, "s"
      if drafts.saveIndex(state.catalog) then return end
      state.route, draft.proof = "", "-"
    end
    note(view, "shovey_save_failed")
  end
  state.check = search.status == "never" and "editor_never" or "editor_unknown"
end

local function remember(history, entry, limit)
  if #history >= limit then table.remove(history, 1) end
  history[#history + 1] = entry
end

local function paint(view, cell)
  local state, stroke = view.editor, view.editor.stroke
  if cell < 0 or stroke.cell == cell then return end
  stroke.cell = cell
  if state.picking then
    state.brush, state.picking = state.board.ground[cell], false
  elseif edit.paint(state.board, state.brush, cell) then
    if not stroke.changed then
      if not state.draft then
        state.draft = drafts.add(state.catalog, state.from, state.board)
        if not state.draft then
          state.board = stroke.before
          note(view, "editor_full")
          return
        end
      end
      remember(state.undo, stroke.before, 64)
      stroke.changed = true
    end
    state.preview, state.layers = nil, nil
  end
end

local function undo(view)
  local state = view.editor
  local previous = table.remove(state.undo)
  if previous then
    state.board = previous
    changed(view)
  end
end

local function preview(source)
  local game = { ground = {}, objects = {}, tiles = source.tiles, decorations = source.decorations, light_from = {},
    direction = 1, powers = 0, moves = 0, player = edit.player(source) }
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local kind, tile = source.ground[at], source.tiles[at]
    local movable = rules.ShoveyMovable(kind)
    local decor = source.decorations[at]
    game.ground[at] = not movable and kind ~= 10 and kind ~= 0 and kind or
      (rules.ShoveyBlockingDecoration(decor) and decor or (rules.ShoveyCosmeticTile(tile) and 0 or tile))
    game.objects[at], game.light_from[at] = movable and kind or 0, 4
  end
  return game
end

local function pieceArt(view, kind, x, y, size)
  local sprite
  if kind == 10 then
    sprite = board.PlayerSprite({ direction = 3, powers = 0 }, false, 0)
  elseif kind == 0 then
    theme.text("×", x, y, size, size, 25)
    return
  else
    local cell = kind >= 512 and kind - 512 or (kind >= 256 and kind - 256 or kind)
    sprite = board.KindSprite(nil, cell, -1, view.now, false)
  end
  if sprite and view.sheet.frames["portrait/" .. sprite] then
    love.graphics.setColor(1, 1, 1, 1)
    atlas.draw(view.sheet, sprite, false, x, y, size, size)
  end
end

local function brushLabel(kind)
  for index, item in ipairs(palette.kinds) do
    if item == kind then return text(palette.keys[index]) end
  end
  for index, item in ipairs(palette.kinds) do
    if item >= 256 and item < 512 and item - 256 == kind then return text(palette.keys[index]) end
  end
  return text("editor_object")
end

local function endName(view, commit)
  local state = view.editor
  if state.nameFocus then
    state.nameFocus = false
    love.keyboard.setTextInput(false)
    if commit and state.nameField then
      local value = require("./sharing").trim(state.nameField.text)
      if state.draft.name ~= value then
        state.draft.name = value
        if not drafts.saveIndex(state.catalog) then note(view, "shovey_save_failed") end
      end
    end
  end
end

local function startTest(view)
  local state = view.editor
  endName(view)
  local game = {}
  local data = edit.hex(state.board)
  if not rules.ShoveyLoadData(game, 0, data) then
    note(view, "editor_never")
    return false
  end
  local campaign = { count = 0, boards = { [0] = data }, solutions = { [0] = state.route } }
  state.test = { game = game, campaign = campaign, route = "", undo = {}, tickAt = view.now + 1 }
  return true
end

function editor.draw(view)
  local state = view.editor
  local width, height = view.width, view.height
  theme.header(view, 52, "", function() endName(view); view:back() end)
  theme.icon(view, 60, 6, 40, icons .. "levels.png", function() endName(view); view:open("editor_levels") end, true)
  theme.text(state.draft and name(state.draft) or text("editor_new_level"), 112, 6, width - 312, 40, 17, "center", nil, true)
  button(view, width - 196, 6, 88, 40, text("editor_undo"), #state.undo > 0 and function() undo(view) end or nil)
  button(view, width - 104, 6, 96, 40, text("editor_play"), function()
    if startTest(view) then view:open("editor_test") end
  end)
  local status
  if not state.draft then
    status = say("editor_story_note", state.from)
  elseif state.draft.proof == "-" then
    status = state.search and say("editor_checking", state.search.count) or text(state.check or "editor_check_waiting")
  else
    local proof = state.draft.proof
    status = text(proof == "p" and "editor_proven_played" or (proof == "s" and "editor_proven_solver" or "editor_proven_download"))
  end
  if state.notice and view.now < state.noticeUntil then status = state.notice end
  theme.text(status, 16, 50, width - 32, 24, 14, "center", nil, true)
  local areaWidth, areaHeight = width - 16, height - 86
  local boardHeight = math.min(areaWidth * (view.landscape and 3 / 5 or 5 / 3), areaHeight * (view.landscape and 0.68 or 0.62))
  state.grid = board.layout(8, 78, areaWidth, boardHeight, view.landscape, true)
  if not state.preview or state.landscape ~= view.landscape then
    state.preview = preview(state.board)
    state.layers = board.layers(state.preview, 0, view.landscape)
    state.landscape = view.landscape
  end
  board.draw(view.sheet, state.preview, state.grid, state.layers, 0, true)
  local y = 86 + boardHeight
  button(view, 8, y, 88, 40, text("editor_pick"), function() state.picking = not state.picking end, state.picking)
  pieceArt(view, state.brush, 104, y + 2, 36)
  theme.text(state.picking and text("editor_pick_hint") or brushLabel(state.brush), 148, y, width - 156, 40, 14, "left")
  y = y + 48
  if state.draft then
    if not state.nameFocus then state.nameField = field.new(state.draft.name, 64) end
    fieldView.draw(view, state.nameField, 8, y, areaWidth - 104, 40, text("editor_name_hint"), state.nameFocus, function()
      state.nameFocus = true
      love.keyboard.setTextInput(true)
    end)
    button(view, width - 104, y, 96, 40, text(state.deleteArmed and "editor_delete_confirm" or "editor_delete"), function()
      endName(view)
      if state.deleteArmed then
        if drafts.remove(state.catalog, state.draft) then view:back() else note(view, "shovey_save_failed") end
      else
        state.deleteArmed = true
        note(view, "editor_delete_again")
      end
    end)
    y = y + 48
  end
  local half = (areaWidth - 6) / 2
  button(view, 8, y, half, 36, text("editor_tiles"), function() state.tiles, view.scroll = true, 0 end, state.tiles)
  button(view, 14 + half, y, half, 36, text("editor_objects"), function() state.tiles, view.scroll = false, 0 end, not state.tiles)
  y = y + 42
  local paletteHeight = math.max(0, height - y - 8)
  local columns = math.max(1, math.floor((areaWidth - 8) / 52))
  local count = 0
  theme.scrollClip(view, 8, y, areaWidth, paletteHeight)
  for _, kind in ipairs(palette.kinds) do
    if (kind >= 256 and kind < 512) == state.tiles then
      local x = 8 + count % columns * 52
      local top = y + math.floor(count / columns) * 52 - view.scroll
      if top + 48 > y and top < y + paletteHeight then
        button(view, x, top, 48, 48, "", function() state.brush, state.picking = kind, false end,
          kind == state.brush and not state.picking, brushLabel(kind))
        pieceArt(view, kind, x + 6, top + 6, 36)
      end
      count = count + 1
    end
  end
  theme.unclip(view)
  view.scrollMax = math.max(0, math.ceil(count / columns) * 52 - paletteHeight)
  view.scroll = math.min(view.scrollMax, view.scroll)
end

local function saveProof(view)
  local state, test = view.editor, view.editor.test
  local draft = state.draft
  if not test.game.won or not draft or draft.completed or test.overflow then return end
  local verification = {}
  assert(rules.ShoveyLoadData(verification, 0, edit.hex(state.board)))
  for index = 1, #test.route do replay.action(verification, string.sub(test.route, index, index)) end
  if not verification.won or verification.lost then return end
  if draft.proof == "-" or state.route == "" then
    if not drafts.saveLevel(draft, state.board, test.route) then note(view, "shovey_save_failed"); return end
    state.route, draft.proof = test.route, "p"
  end
  draft.completed = true
  if not drafts.saveIndex(state.catalog) then
    draft.completed = false
    note(view, "shovey_save_failed")
  end
end

local function record(test, letter)
  if #test.route < drafts.MAX_ROUTE then test.route = test.route .. letter else test.overflow = true end
end

local function testAct(view, direction)
  local test = view.editor.test
  local game = test.game
  if test.slide or game.won or game.lost then return end
  local before = rules.ShoveyCopy(game)
  local frames, changed = replay.frames(game, direction)
  local final = frames[#frames]
  local turned = direction >= 0 and bit.band(before.powers, rules.SHOVEY_AMMO) ~= 0 and before.direction ~= final.direction
  if not changed and not turned then return end
  remember(test.undo, { game = before, route = test.route }, 120)
  record(test, direction < 0 and "f" or tostring(direction))
  test.game, test.layers = frames[1], nil
  if changed then
    test.effects = effects.record(test.effects, before, test.game, view.now)
    play.sound(view, rules.ShoveyEvent(before, final))
  end
  if #frames > 1 then
    test.slide = { frames = frames, index = 2, at = view.now + 0.06 }
  else
    saveProof(view)
  end
end

local function testUndo(view)
  local test = view.editor.test
  local entry = table.remove(test.undo)
  if entry then
    test.game, test.route = entry.game, entry.route
    test.slide, test.layers, test.effects = nil, nil, nil
  end
end

function editor.update(view)
  local test = view.editor.test
  local slide = test.slide
  if slide and view.now >= slide.at then
    local nextFrame = slide.frames[slide.index]
    test.effects = effects.record(test.effects, test.game, nextFrame, view.now)
    test.game, test.layers = nextFrame, nil
    slide.index, slide.at = slide.index + 1, slide.at + 0.06
    if slide.index > #slide.frames then test.slide = nil; saveProof(view) end
  end
  if view.editor.gesture and not test.slide and not test.game.won and not test.game.lost then
    local direction = controls.hold(view.editor.gesture, view.editor.grid, test.game.player, view.now)
    if direction >= 0 then testAct(view, direction) end
  end
  if not test.slide and not test.game.won and not test.game.lost and view.now >= test.tickAt then
    test.tickAt = view.now + 1
    local before = rules.ShoveyCopy(test.game)
    if rules.ShoveyTick(test.game) then
      test.effects = effects.record(test.effects, before, test.game, view.now)
      record(test, "t")
      test.layers = nil
      saveProof(view)
    end
  end
end

function editor.testDraw(view)
  local state, width, height = view.editor, view.width, view.height
  local test = state.test
  theme.header(view, 52, "")
  local editWidth = math.min(96, width - 252)
  button(view, 8, 6, editWidth, 40, text("editor_edit"), function() view:back() end)
  if not test.game.won and not test.slide then
    theme.icon(view, editWidth + 12, 6, 40, icons .. "hint.png", function() view:open("editor_hints") end, true)
  end
  if width >= 440 then theme.text(text("editor_testing"), 152, 6, width - 352, 40, 17, "center", nil, true) end
  button(view, width - 196, 6, 88, 40, text("editor_undo"), #test.undo > 0 and function() testUndo(view) end or nil)
  button(view, width - 104, 6, 96, 40, text("editor_restart"), function() startTest(view) end)
  local game = test.game
  local status = game.won and (state.draft and "editor_won_proof" or "editor_won") or
    (game.lost and "editor_lost" or (rules.ShoveyRemaining(game) == 0 and "editor_ready_classic" or nil))
  if status then theme.text(text(status), 16, 48, width - 32, 28, 14, "center", nil, true) end
  state.grid = board.layout(8, 80, width - 16, height - 88, view.landscape, true)
  test.grid = state.grid
  local phase = math.floor(view.now * 10)
  if not test.layers or phase ~= test.phase or view.landscape ~= test.landscape then
    test.layers, test.phase, test.landscape = board.layers(game, view.now, view.landscape), phase, view.landscape
  end
  local pose = effects.playerPose(test.effects, game.player, view.now)
  local glides = effects.glides(test.effects, view.now)
  board.draw(view.sheet, game, state.grid, test.layers, 0, true, view.now, nil, pose, glides)
  effects.draw(view.sheet, state.grid, test.effects, game, view.now)
  if not game.won and not game.lost and bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 then
    button(view, width - 124, height - 64, 110, 48, text("editor_throw"), function() testAct(view, -1) end)
  end
end

local function copyExport(view)
  love.system.setClipboardText(view.editor.export)
  note(view, "editor_copied_text")
end

function editor.exportDraw(view)
  local state, width, height = view.editor, view.width, view.height
  button(view, 8, 6, 96, 40, text("editor_back"), function() view:back() end)
  theme.text(text("editor_export"), 112, 6, width - 232, 40, 20, "center")
  local copy
  if state.exportCount > 0 then copy = function() copyExport(view) end end
  button(view, width - 112, 6, 104, 40, text("editor_copy"), copy)
  local status = say(state.exportCount == 0 and "editor_export_none" or "editor_export_note", state.exportCount)
  if state.notice and view.now < state.noticeUntil then status = state.notice end
  theme.text(status, 16, 52, width - 32, 44, 14)
  if state.exportCount == 0 then return end
  theme.box(16, 100, width - 32, height - 108, theme.base, theme.border, 10)
  theme.scrollClip(view, 24, 108, width - 48, height - 124)
  local font = theme.font(14)
  local value = state.exportSelection
  selection.layout(value, font, width - 48)
  view.scrollMax = math.max(0, #value.lines * value.lineHeight - (height - 124))
  love.graphics.setFont(font)
  selection.draw(value, 24, 108, height - 124, view.scroll, theme)
  theme.unclip(view)
end

function editor.press(view, x, y)
  local state = view.editor
  if view.page == "editor_export" and state.exportSelection and x >= 24 and x < view.width - 24 and y >= 108 and y < view.height - 16 then
    state.selectingExport = true
    selection.point(state.exportSelection, x - 24, y - 108 + view.scroll, love.keyboard.isDown("lshift", "rshift"))
    return
  end
  if not state.grid or board.cellAt(state.grid, x, y) < 0 then return end
  if view.page == "editor_edit" then
    endName(view)
    state.stroke = { before = edit.copy(state.board), cell = -1 }
    paint(view, board.cellAt(state.grid, x, y))
  elseif view.page == "editor_test" then
    state.gesture = { x = x, y = y }
  end
end

function editor.move(view, x, y)
  local state = view.editor
  if view.page == "editor_export" and state.selectingExport then
    selection.point(state.exportSelection, x - 24, y - 108 + view.scroll, true)
    view.scroll = math.max(0, math.min(view.scrollMax, selection.scroll(state.exportSelection, view.scroll, view.height - 124)))
    return true
  elseif view.page == "editor_edit" and state.stroke then
    paint(view, board.cellAt(state.grid, x, y))
    return true
  elseif view.page == "editor_test" and state.gesture then
    local direction = controls.drag(state.gesture, state.grid, x, y)
    if direction >= 0 then testAct(view, direction) end
    return true
  end
  return false
end

function editor.cancelPointer(view)
  local state = view.editor
  if state.stroke and state.stroke.changed then changed(view) end
  state.stroke, state.gesture, state.selectingExport = nil, nil, nil
end

function editor.release(view, x, y)
  local state = view.editor
  if view.page == "editor_export" then state.selectingExport = nil
  elseif view.page == "editor_edit" and state.stroke then
    editor.cancelPointer(view)
  elseif view.page == "editor_test" and state.gesture then
    local direction = controls.release(state.gesture, state.grid, state.test.game.player, x, y)
    if direction >= 0 then testAct(view, direction) end
    state.gesture = nil
  end
end

function editor.key(view, key)
  local state = view.editor
  if public.key(view, key) then return true end
  if state.nameFocus then
    if (key == "return" or key == "kpenter") and (state.composition or state.committedAt == view.now) then return true end
    local result = fieldView.key(state.nameField, key)
    if result == "commit" or result == "blur" then endName(view, result == "commit") end
    return true
  elseif view.page == "editor_edit" and (key == "z" or key == "backspace") then
    undo(view)
    return true
  elseif view.page == "editor_export" and state.exportCount > 0 then
    if selection.key(state.exportSelection, key, love.keyboard.isDown("lshift", "rshift"), love.keyboard.isDown("lctrl", "rctrl", "lgui", "rgui"), love.system.setClipboardText) then
      view.scroll = math.max(0, math.min(view.scrollMax, selection.scroll(state.exportSelection, view.scroll, view.height - 124)))
      return true
    end
  elseif view.page == "editor_test" then
    local direction = controls.GameKeyDirection(key, view.landscape)
    if direction >= 0 or key == "space" then
      testAct(view, direction)
    elseif key == "z" or key == "backspace" then
      testUndo(view)
    elseif key == "r" then
      startTest(view)
    elseif key == "h" and not state.test.slide and not state.test.game.won then
      view:open("editor_hints")
    else
      return false
    end
    return true
  end
  return false
end

function editor.textinput(view, value)
  local state = view.editor
  if public.textinput(view, value) then return end
  if state and state.nameFocus then
    if state.composition then state.committedAt = view.now end
    state.composition = nil
    field.insert(state.nameField, value)
  end
end

function editor.textedited(view, value)
  if public.textedited(view, value) then return end
  if view.editor and view.editor.nameFocus then view.editor.composition = value ~= "" and value or nil end
end
function editor.accountUpdate(view)
  local changed, switched = drafts.pump(view.now)
  if not view.editor then return end
  if switched and string.sub(view.page, 1, 7) == "editor_" then
    view.editor = { catalog = drafts.catalog(), brush = 0, tiles = true }
    love.keyboard.setTextInput(false)
    view:open("editor_levels")
  elseif changed then
    local state, current = view.editor, drafts.catalog()
    state.catalog = current
    if state.draft then
      local replacement
      for _, draft in ipairs(current.levels) do if draft.record == state.draft.record then replacement = draft; break end end
      if not replacement then
        state.draft, state.board, state.test = nil, nil, nil
        endName(view)
        if string.sub(view.page, 1, 7) == "editor_" then view:open("editor_levels") end
      else
        state.draft = replacement
        if not state.stroke and not state.nameFocus and view.page == "editor_edit" then
          local source, route = drafts.loadLevel(replacement)
          if source and edit.hex(source) ~= edit.hex(state.board) then
            state.board, state.route, state.undo, state.preview, state.layers = source, route, {}, nil, nil
          end
        end
      end
    end
  end
  public.pump(view)
end
editor.collectionsDraw, editor.exploreDraw, editor.importDraw = public.collections, public.explore, public.import
return editor
