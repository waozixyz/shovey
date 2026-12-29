-- Same Level 1 board, player and controls, with separate or combined margins.
local board = require("../../game/play/shovey_board")
local play = require("../../game/play/shovey_view")
local locales = require("../../game/i18n/locales")

return function(sheet, game)
  assert(locales.select("en"))
  local w, h = 390, 844
  local target = love.graphics.newCanvas(w, h)
  local grid = board.layout(8, 52, w - 16, h - 60, false, true)
  local layers = board.layers(game, 0, false)
  layers.changes = 0
  local view = { width = w, height = h, game = game, grid = grid }
  local actions = {}
  for _, name in ipairs({"back", "journal", "restart", "hint", "settings"}) do
    actions[name] = function() return name end
  end
  local function sample(combine, count, hints)
    local function draw()
      view.targets = {}
      local frame = play.surround(view, actions, false, hints, combine)
      board.draw(sheet, game, grid, layers, 0, true, 0, nil, nil, nil, false, frame)
      assert(#view.targets == 5 and view.targets[4].action() == "hint")
    end
    local start = love.timer.getTime()
    for i = 1, count do target:renderTo(draw) end
    local pixels = target:newImageData()
    return (love.timer.getTime() - start) * 1000, pixels
  end
  for _, hints in ipairs({3, 12, 3}) do
    local _, combined = sample(true, 1, hints)
    local _, separate = sample(false, 1, hints)
    assert(combined:getString() == separate:getString(), "toolbar invalidated the terrain")
  end
  for i = 1, 5 do
    local a, b
    if i % 2 == 1 then a = sample(false, 12, 3); b = sample(true, 12, 3)
    else b = sample(true, 12, 3); a = sample(false, 12, 3) end
    print("12 board frames ms separate / combined", a, b)
  end
end
