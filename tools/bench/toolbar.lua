-- Measure the same four cached board margins with direct or retained controls.
local board = require("../../game/play/shovey_board")
local play = require("../../game/play/shovey_view")
local locales = require("../../game/i18n/locales")
return function(actions)
  assert(locales.select("en"))
  local w, h = 390, 844
  local target = love.graphics.newCanvas(w, h)
  local function painter(kept)
    local view = { width = w, height = h, game = { level = 1 },
      grid = board.layout(8, 52, w - 16, h - 60, false, true) }
    return function()
      view.targets = {}
      if kept then play.surround(view, actions, false, 3)
      else
        play.surround(view)
        play.toolbar(view, actions, false, 3)
      end
      assert(#view.targets == 5)
    end
  end
  local direct, retained = painter(false), painter(true)
  local function picture(draw)
    target:renderTo(function() love.graphics.clear(0, 0, 0, 1); draw() end)
    return target:newImageData():getString()
  end
  assert(picture(direct) == picture(retained))
  local function sample(draw)
    local start = love.timer.getTime()
    for i = 1, 12 do target:renderTo(draw) end
    target:newImageData()
    return (love.timer.getTime() - start) * 1000
  end
  for i = 1, 5 do
    local a, b
    if i % 2 == 1 then a = sample(direct); b = sample(retained)
    else b = sample(retained); a = sample(direct) end
    print("12 toolbar frames ms direct / retained", a, b)
  end
end
