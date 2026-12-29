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
  local star, calls = theme.star, 0
  theme.star = function(...) calls = calls + 1; star(...) end
  local label, labels = theme.text, 0
  theme.text = function(...) labels = labels + 1; label(...) end
  local score, stars = 1000, 3
  function view:score() return score, stars end
  function view:open(page) self.opened = page end
  function view:resume() self.resumed = true end
  local function picture(now, direct)
    view.now, view.targets = now, {}
    local frame = view.boardFrame
    if direct then view.boardFrame = nil end
    canvas:renderTo(function()
      love.graphics.clear(245 / 255, 236 / 255, 217 / 255, 1)
      result.draw(view)
    end)
    view.boardFrame = frame
    assert(#view.targets == 2)
    view.targets[1].action()
    view.targets[2].action()
    assert(view.opened == "levels" and view.resumed)
    view.opened, view.resumed = nil, nil
    return canvas:newImageData():getString()
  end
  view.resultGame, view.reward = nil, nil
  local start = picture(0)
  assert(start == picture(0, true), "first result differs")
  local middle = picture(0.2, true)
  labels = 0
  assert(start ~= middle and middle == picture(0.2), "animated result differs")
  print("Warm animated result text draws", labels)
  assert(labels == 0)
  theme.text = label
  local function checkStars(now, expected)
    local direct = picture(now, true)
    calls = 0
    assert(direct == picture(now), "star animation differs at " .. now)
    print("Result stars drawn", now, calls)
    assert(calls == expected)
  end
  checkStars(0.30, 3)
  checkStars(0.35, 2)
  checkStars(0.38, 2)
  checkStars(0.44, 1)
  checkStars(0.46, 1)
  checkStars(0.50, 0)
  -- Replay can return to an earlier phase with the same score and locale.
  checkStars(0.15, 3)
  local expected = picture(1, true)
  assert(expected == picture(1), "settled result differs")
  calls = 0
  local draw, area = love.graphics.draw, 0
  love.graphics.draw = function(image, quad, ...)
    if image == view.boardFrame.image then
      if type(quad) == "number" then area = area + view.width * view.height
      else
        local _, _, w, h = quad:getViewport()
        area = area + w * h / view.boardFrame.dpi ^ 2
      end
    end
    draw(image, quad, ...)
  end
  assert(expected == picture(2), "reused result differs")
  love.graphics.draw = draw
  print("Settled result area, viewport and copied", view.width * view.height, area)
  assert(area > 0 and area < view.width * view.height * 0.75, "copied blank result margins")
  print("Warm result star draws", calls)
  assert(calls == 0)
  view.resultGame = nil
  assert(picture(2) == start, "a replay retained settled stars")
  score, stars, view.reward = 510, 1, 5
  assert(locales.select("en"))
  local changed = picture(3, true)
  assert(changed ~= expected and changed == picture(3), "result changed without repainting")
  theme.star = star
end

-- Match the opening board against drawing every effect, including the
-- frames where only the animal timer is alive. Use the same clock and grid.
local function openingEffects()
  local effects = require("../game/play/board_effects")
  local engine = require("../game/puzzle/engine")
  local campaign = require("./test_support").campaign()
  local sheet = require("../game/ui/sprite_atlas").load()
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
