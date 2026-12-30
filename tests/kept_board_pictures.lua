-- Draw every level from its kept layers and from new ones, before and during its
-- solution and while its animals move, and compare the pictures. Built and run by kept_board_test.sh.
local atlas = require("../game/ui/sprite_atlas")
local board = require("../game/play/shovey_board")
local effects = require("../game/play/board_effects")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local rules = require("../game/puzzle/rules")
local fixture = require("./test_support")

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
  assert(love.filesystem.setSource("."))
  local reused, preparations = 0, 0
  local campaign = fixture.campaign()
  local sheet, compared, moved, wandered, blocks = atlas.load(), 0, 0, 0, 0
  for number = 1, campaign.count do
    if number % parts == part then
      for turn = 0, 1 do
        local landscape = turn == 1
        -- Exercise the offset between the cached terrain and the destination.
        local grid = board.layout(5, 7, landscape and 320 or 192, landscape and 192 or 320, landscape, true)
        local canvas = love.graphics.newCanvas(grid.columns * grid.cell + 10, grid.rows * grid.cell + 14)
        local game, walls, now, animals = {}, {}, 1, nil
        assert(engine.ShoveyLoad(campaign, game, number))
        local layers = board.layers(game, now, landscape, walls)
        layers.changes = 0
        local solution = levels.ShoveyLevelSolution(campaign, number)
        for step = 0, math.min(STEPS, #solution) do
          if step > 0 then
            local before = rules.ShoveyCopy(game)
            replay.action(game, string.sub(solution, step, step))
            now = now + 0.53
            local changes, objects = layers.changes, layers.steps
            local kept = board.afterMove(layers, before, game, now, landscape, walls)
            if kept and kept.steps ~= objects and kept.changes == changes then reused = reused + 1 end
            if kept then moved = moved + 1 end
            layers = kept or board.layers(game, now, landscape, walls)
            layers.changes = layers.changes or 0
            local stepped, steps
            animals, stepped, steps = effects.wander(animals, game, now)
            if stepped then
              wandered = wandered + 1
              board.afterAnimals(layers, steps, game, now, landscape, walls)
            end
            local ticked, cells = rules.ShoveyBlocksTick(game)
            if ticked then
              local after = layers
              for _, block in ipairs(cells) do after = after and board.afterBlocks(after, block, game, now, landscape, walls) end
              if after then blocks = blocks + 1 end
              layers = after or board.layers(game, now, landscape, walls)
              layers.changes = layers.changes or 0
            end
            board.animate(layers, game, now, landscape)
          end
          local ready = rules.ShoveyRemaining(game) == 0
          local function draw(shown, crossing)
            return picture(canvas, function()
              grid.crossing = crossing
              if crossing then
                love.graphics.push("all")
                love.graphics.setScissor(3, 12, 180, 180)
                love.graphics.translate(2, -3)
              end
              board.draw(sheet, game, grid, shown, 0, true, now, nil, nil, nil, ready)
              if crossing then love.graphics.pop() end
            end)
          end
          local fresh = board.layers(game, now, landscape)
          if step == 0 then
            assert(draw(layers, true) == draw(fresh, true), "crossing differs at level " .. number)
            -- The title prepares the first picture bit by bit.
            local state, outline, prepared = {}, {}, nil
            repeat
              local layer, first = state.layer or 1, state.cell or 0
              prepared = board.prepare(sheet, state, game, grid, outline, now, true)
              preparations = preparations + 1
              if layer <= 3 and state.layer then
                local last = state.layer == layer and state.cell - 1 or rules.SHOVEY_CELLS - 1
                local occupied = 0
                for at = first, last do
                  if state.layers[layer][at] then occupied = occupied + 1 end
                end
                assert(occupied <= 2, "too many cells prepared together")
                if state.layer == layer then assert(occupied == 2, "yielded on empty cells") end
              end
            until prepared
            assert(draw(prepared) == draw(board.layers(game, now, landscape)), "prepared level " .. number .. " differs")
          end
          local fast, plain = draw(layers), draw(fresh)
          assert(fast == plain, "level " .. number .. " step " .. step .. (landscape and " sideways" or "") .. " differs")
          compared = compared + 1
        end
      end
    end
  end
  assert(compared > 0 and moved > 0 and wandered > 0)
  print(string.format("Kept boards match in %d pictures of part %d; %d followed a move, %d an animal", compared, part, moved, wandered))
  print("Board preparation steps: " .. preparations)
  print("Block ticks that kept the board: " .. blocks)
  print("Object updates retaining terrain: " .. reused)
  love.event.quit()
end
