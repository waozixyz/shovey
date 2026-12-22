-- Draw every level cell by cell and from the kept layers, before and during its
-- solution, and compare the pictures. Built and run by kept_board_test.sh.
local atlas = require("../game/ui/sprite_atlas")
local board = require("../game/play/shovey_board")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local rules = require("../game/puzzle/rules")

local part, parts = tonumber(os.getenv("SHOVEY_BOARD_PART") or "0"), tonumber(os.getenv("SHOVEY_BOARD_PARTS") or "1")
local STEPS = 12

function love.conf(settings)
  settings.identity = "shovey-kept-board"
  settings.window.width, settings.window.height = 320, 320
end

local function picture(canvas, draw)
  canvas:renderTo(function()
    love.graphics.clear(0, 0, 0, 1)
    draw()
  end)
  return canvas:newImageData():getString()
end

function love.load()
  local campaign = levels.ReadCampaign(assert(love.filesystem.read("levels/approved.json")),
    love.filesystem.read("levels/secret.json"))
  local sheet, compared, moved = atlas.load(), 0, 0
  for number = 1, campaign.count do
    if number % parts == part then
      for turn = 0, 1 do
        local landscape = turn == 1
        local grid = board.layout(0, 0, landscape and 320 or 192, landscape and 192 or 320, landscape, true)
        local canvas = love.graphics.newCanvas(grid.columns * grid.cell, grid.rows * grid.cell)
        local game, walls, now = {}, {}, 1
        assert(engine.ShoveyLoad(campaign, game, number))
        local layers = board.layers(game, now, landscape, walls)
        layers.changes = 0
        local solution = levels.ShoveyLevelSolution(campaign, number)
        for step = 0, math.min(STEPS, #solution) do
          if step > 0 then
            local before = rules.ShoveyCopy(game)
            replay.action(game, string.sub(solution, step, step))
            now = now + 0.13
            local kept = board.afterMove(layers, before, game, now, landscape, walls)
            if kept then moved = moved + 1 end
            layers = kept or board.layers(game, now, landscape, walls)
            layers.changes = layers.changes or 0
            board.animate(layers, game, now, landscape)
          end
          local ready = rules.ShoveyRemaining(game) == 0
          local function draw() board.draw(sheet, game, grid, layers, 0, true, now, nil, nil, nil, ready) end
          local fast = picture(canvas, draw)
          local changes = layers.changes
          layers.changes, layers.moss = nil, nil
          local plain = picture(canvas, draw)
          layers.changes = changes
          assert(fast == plain, "level " .. number .. " step " .. step .. (landscape and " sideways" or "") .. " differs")
          compared = compared + 1
        end
      end
    end
  end
  assert(compared > 0 and moved > 0)
  print(string.format("Kept boards match in %d pictures of part %d; %d followed a move", compared, part, moved))
  love.event.quit()
end
