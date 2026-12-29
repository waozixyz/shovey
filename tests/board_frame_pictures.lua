-- Compare the visible frame with the full backdrop used during island crossings.
local locales = require("../game/i18n/locales")
local board = require("../game/play/shovey_board")
local play = require("../game/play/shovey_view")
local orientation = require("../game/ui/orientation")

function love.conf(settings)
  settings.identity = "shovey-board-frame-test"
end

function love.load()
  assert(love.filesystem.setSource("."))
  local view = { game = { level = 1 } }
  local actions = {}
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
        assert(#view.targets == 5)
        for i, name in ipairs({"back", "journal", "restart", "hint", "settings"}) do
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
  end
  print("Board frame matches full backdrop before and after resize")
  if os.getenv("SHOVEY_TOOLBAR_SAMPLES") == "1" then
    require("../tools/bench/toolbar")(actions)
  end
  love.event.quit()
end
