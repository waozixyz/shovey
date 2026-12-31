-- Compare the visible frame with the full backdrop used during island crossings.
local locales = require("../game/i18n/locales")
local board = require("../game/play/shovey_board")
local result = require("../game/play/result_view")
local theme = require("../game/ui/shovey_theme")
local play = require("../game/play/shovey_view")
local orientation = require("../game/ui/orientation")

function love.conf(settings)
  settings.identity = "shovey-board-frame-test"
end

local function results(view, canvas)
  local star, stars = theme.star, 0
  theme.star = function(...) stars = stars + 1; star(...) end
  local label, labels = theme.text, 0
  theme.text = function(...) labels = labels + 1; label(...) end
  local score, earned = 1000, 3
  function view:score() return score, earned end
  function view:open(page) self.opened = page end
  function view:resume() self.resumed = true end
  local directory = os.getenv("SHOVEY_RESULT_OUTPUT")
  local function picture(now, name)
    view.now, view.targets, stars, labels = now, {}, 0, 0
    canvas:renderTo(function()
      love.graphics.clear(245 / 255, 236 / 255, 217 / 255, 1)
      result.draw(view)
    end)
    -- Next works from the first picture on.
    assert(#view.targets == 2)
    view.targets[1].action()
    view.targets[2].action()
    assert(view.opened == "levels" and view.resumed)
    view.opened, view.resumed = nil, nil
    local data = canvas:newImageData()
    if directory and name then
      local out = assert(io.open(string.format("%s/%dx%d-%s.png", directory, view.width, view.height, name), "wb"))
      out:write(data:encode("png"):getString())
      out:close()
    end
    return data:getString()
  end
  view.resultGame, view.resultCard, view.resultPieces, view.reward = nil, nil, nil, 5
  -- The card is painted in parts while the board still shows.
  view.targets = {}
  local parts = 1
  while not result.prepare(view) do parts = parts + 1 end
  assert(parts > 4 and #view.targets == 0, "the card is not prepared in parts")
  local start = picture(0, "000")
  assert(labels == 0 and stars == 0, "a prepared card is painted again")
  local seen, last = 1, start
  for step = 1, 28 do
    local now = step * 0.04
    local shown = picture(now, string.format("%03d", now * 100))
    if shown ~= last then seen, last = seen + 1, shown end
    -- The score and coins join the card once, when all of it has come to rest.
    assert(stars == 0 and labels <= (now < result.DONE and 0 or 2), "the card is painted while it moves")
  end
  print("Result pictures that differ", seen)
  assert(seen >= 24, "the result does not move evenly")
  local settled = picture(result.DONE + 0.1, "settled")
  local draw, draws = love.graphics.draw, 0
  love.graphics.draw = function(...) draws = draws + 1; draw(...) end
  assert(settled == picture(5) and labels == 0 and stars == 0, "a settled result still changes")
  love.graphics.draw = draw
  assert(draws == 2, "a settled result is more than its card and the Levels button")
  -- A result that opens without preparation looks the same.
  view.resultGame, view.resultCard, view.resultPieces = nil, nil, nil
  assert(picture(6) == start, "a replay retained the settled card")
  assert(picture(6 + result.DONE + 0.1) == settled, "an unprepared result differs")
  score, earned, view.reward = 510, 1, nil
  assert(locales.select("en"))
  local changed = picture(9, "changed")
  assert(changed ~= settled and changed == picture(10), "a changed result is not painted at once")
  theme.star, theme.text = star, label
end

-- Match the opening board against drawing every effect, including the
-- frames where only the animal timer is alive. Use the same clock and grid.
local function openingEffects()
  local effects = require("../game/play/board_effects")
  local engine = require("../game/puzzle/engine")
  local campaign = require("./test_support").campaign()
  local sheet = require("../game/ui/sprite_atlas").load()
  -- With no saved campaign the first Play must not checksum the whole map.
  local progress = require("../game/profile/progress")
  local opening = { game = {}, campaign = campaign, sheet = sheet, web = true, now = 0,
    width = 390, height = 844, progress = progress.ShoveyProgressNew(), rewards = { chest = 0 } }
  function opening:latestLevel() return 1 end
  assert(engine.ShoveyLoad(campaign, opening.game, 1))
  for step = 1, 500 do
    if play.prepareOpening(opening) then break end
    assert(step < 500, "opening never finished")
  end
  assert(campaign.boardMarks and campaign.boardMarks[1], "first save still checksums the full map")
  local saved = progress.ShoveyCampaignSave(campaign, opening.progress, opening.game)
  campaign.boardMarks = nil
  assert(saved == progress.ShoveyCampaignSave(campaign, opening.progress, opening.game))
  for _, size in ipairs({ {390, 844}, {820, 480} }) do
    local view = { game = {}, mini = true, offerControls = true, campaign = campaign, sheet = sheet,
      width = size[1], height = size[2], now = 0, tickAt = 1, rewards = { chest = 0 } }
    local game = view.game
    assert(engine.ShoveyLoad(campaign, game, 1))
    local canvas = love.graphics.newCanvas(view.width, view.height)
    local function picture(full)
      view.targets = {}
      canvas:renderTo(function()
        love.graphics.clear(0, 0, 0, 1)
        if not full then play.draw(view); return end
        local state, now = view.effects, view.now
        local frame = play.surround(view, view.playActions, false, campaign.count, true)
        local pose = effects.playerPose(state, game.player, now)
        local glides = effects.glides(state, now)
        board.draw(sheet, game, view.grid, view.layers, 0, true, now, nil, pose, glides, view.layers.ready, frame)
        effects.draw(sheet, view.grid, state, game, now)
      end)
      return canvas:newImageData():getString()
    end
    local function compare()
      local actual = picture(false)
      assert(actual == picture(true), "effect pixels differ at " .. view.width .. "x" .. view.height .. " time " .. view.now)
      return actual
    end
    play.update(view)
    local state = assert(view.effects)
    local idle = compare()
    for _ = 1, 20 do
      view.now = state.nextAnimal
      play.update(view)
      if next(state.glides) then break end
    end
    assert(next(state.glides), "opening animal never moved")
    view.now = view.now + 0.1
    compare()
    state.portal = { at = game.player, start = view.now - 0.04 }
    local portal = compare()
    state.portal = nil
    assert(portal ~= compare() and portal ~= idle)
    state.list[1] = { kind = "charge", at = game.player, start = view.now - 0.2, duration = 0.65 }
    local charge = compare()
    state.list = {}
    assert(charge ~= compare())
    state.shock = view.now - 0.1
    compare()
    print("Opening effect pixels matched", view.width, view.height)
  end
end

function love.load()
  assert(love.filesystem.setSource("."))
  local view = { game = { level = 1 } }
  local actions = { levels = function() return "levels" end }
  for _, name in ipairs({"back", "journal", "restart", "hint", "settings"}) do
    actions[name] = function() return name end
  end
  for _, size in ipairs({ {480, 820}, {820, 480}, {390, 844}, {377, 661}, {480, 820}, {392, 788, 2.75}, {788, 392, 2} }) do
    local w, h = size[1], size[2]
    view.width, view.height = w, h
    local grid = board.layout(8, 52, w - 16, h - 60, orientation.BoardLandscape(w - 16, h - 60), true)
    view.grid = grid
    local canvas = love.graphics.newCanvas(w, h, { dpiscale = size[3] or 1 })
    local function picture(crossing, buttons, hint, count)
      view.edge, view.targets = crossing, {}
      canvas:renderTo(function()
        love.graphics.clear(1, 0, 1, 1)
        play.surround(view, buttons, hint, count)
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.rectangle("fill", grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell)
      end)
      if buttons then
        local names = view.mini and {"levels", "restart"} or {"back", "journal", "restart", "hint", "settings"}
        assert(#view.targets == #names)
        for i, name in ipairs(names) do
          assert(view.targets[i].action() == name)
        end
      end
      return canvas:newImageData():getString()
    end
    local reference = picture(true)
    assert(picture(false) == reference, "new frame differs at " .. w .. "x" .. h)
    local kept = view.boardFrame
    assert(picture(false) == reference and view.boardFrame == kept, "reused frame differs")
    for _, state in ipairs({{1, "en", false, 3}, {1, "en", false, 12}, {1, "en", true, 12},
      {29, "en", true, 12}, {29, "de", true, 12}}) do
      view.game.level = state[1]
      assert(locales.select(state[2]))
      local full = picture(true, actions, state[3], state[4])
      assert(picture(false, actions, state[3], state[4]) == full, "toolbar differs at " .. w .. "x" .. h)
      local buttons = kept.buttons
      assert(picture(false, actions, state[3], state[4]) == full and kept.buttons == buttons)
      assert(view.boardFrame == kept and buttons[1] == view.targets[1])
    end
    -- An island slide exposes the middle of the frame. The preceding
    -- board may already have painted over it on the shared canvas.
    local function crossing(direct)
      view.edge, view.targets = true, {}
      canvas:renderTo(function()
        love.graphics.clear(1, 0, 1, 1)
        assert(not play.surround(view, actions, true, 12, not direct))
      end)
      view.edge = nil
      assert(#view.targets == 5 and view.targets[3].action() == "restart")
      return canvas:newImageData():getString()
    end
    local direct = crossing(true)
    kept.image:renderTo(function() love.graphics.clear(0, 1, 0, 1) end)
    kept.terrainOwner = {}
    assert(crossing(false) == direct, "old terrain leaked onto crossing")
    local toolbar, rebuilds = play.toolbar, 0
    play.toolbar = function(...) rebuilds = rebuilds + 1; toolbar(...) end
    assert(crossing(false) == direct and view.boardFrame == kept)
    play.toolbar = toolbar
    print("Warm crossing toolbar rebuilds", rebuilds)
    assert(rebuilds == 0)
    view.mini, view.campaign = true, { count = 1003 }
    for _, count in ipairs({1003, 1004}) do
      view.campaign.count = count
      local text, draws = theme.text, 0
      theme.text = function(...) draws = draws + 1; text(...) end
      local full = picture(true, actions, false, count)
      assert(draws == 3 and picture(false, actions, false, count) == full)
      draws = 0
      assert(picture(false, actions, false, count) == full and draws == 0)
      theme.text = text
    end
    view.mini = nil
    results(view, canvas)
    assert(locales.select("de"))
    local back = picture(true, actions, true, 12)
    assert(picture(false, actions, true, 12) == back, "result leaked onto board")
  end
  print("Board frame matches full backdrop before and after resize")
  if os.getenv("SHOVEY_RESULT_SAMPLES") == "1" then require("../tools/bench/result")() end
  if os.getenv("SHOVEY_TOOLBAR_SAMPLES") == "1" then
    require("../tools/bench/toolbar")(actions)
  end
  openingEffects()
  love.event.quit()
end
