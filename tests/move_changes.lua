-- Play every solution through the player's own moves. What a move keeps for the
-- next one must equal a board, a save and walls made anew.
local campaign = require("./test_support").campaign()
local board = require("../game/play/shovey_board")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local play = require("../game/play/shovey_view")
local replay = require("../game/puzzle/level_replay")
local rules = require("../game/puzzle/rules")
local save = play.save
play.save = function() end
local kept, moves, layersKept, reusedButtons = 0, 0, 0, 0
local function same(a, b, name)
  assert(rules.ShoveySameCells(a, b), name)
  for key, value in pairs(a) do assert(type(value) == "table" or b[key] == value, name .. " " .. key) end
  for key, value in pairs(b) do assert(type(value) == "table" or a[key] == value, name .. " " .. key) end
end
-- Several runs can share the levels.
local parts, part = tonumber(os.getenv("SHOVEY_MOVE_PARTS") or 1), tonumber(os.getenv("SHOVEY_MOVE_PART") or 0)
for number = 1 + part, campaign.count, parts do
  local direct = {}
  assert(engine.ShoveyLoad(campaign, direct, number))
  local view = { campaign = campaign, page = "play", mini = true, muted = true, now = 1, walls = {}, boardLandscape = false,
    game = rules.ShoveyCopy(direct) }
  view.layers = board.layers(view.game, 1, false, view.walls)
  local solution = levels.ShoveyLevelSolution(campaign, number)
  for at = 1, #solution do
    local action = string.sub(solution, at, at)
    local name = "level " .. number .. " action " .. at
    -- The player saves between moves and so fills the cache.
    view.checkpointCache = view.checkpointCache or { tracked = true }
    assert(engine.ShoveySave(campaign, view.game, view.checkpointCache) == engine.ShoveySave(campaign, view.game), name)
    -- The player gets ready between two moves, sometimes only in part.
    for _ = 1, at % 9 do play.prepareStep(view) end
    replay.action(direct, action)
    if action == "t" then
      rules.ShoveyTick(view.game)
      view.checkpointCache, view.layers, view.preparing = nil, nil, nil
    else
      local pressed, steps = view.walls.pressed, view.layers.steps
      play.act(view, action == "f" and -1 or tonumber(action))
      if view.layers and view.layers.steps ~= steps and view.walls.pressed == pressed then
        reusedButtons = reusedButtons + 1
      end
      play.finishStep(view)
      if view.slide then
        view.game, view.slide, view.layers = view.slide.frames[#view.slide.frames], nil, nil
      elseif view.checkpointCache and view.checkpointCache.previous then
        -- A tick makes a new cache, which does not name the older copy.
        assert(view.checkpointCache.previous == view.previousBoard and
          rules.ShoveySameCells(view.previousBoard, view.game), name)
        kept = kept + 1
      end
      moves = moves + 1
    end
    same(view.game, direct, name)
    if view.layers then
      local walls = {}
      local layers = board.layers(view.game, 1, false, walls)
      for color in pairs(walls.pressed) do assert(view.walls.pressed[color], name .. " missing button") end
      for color in pairs(view.walls.pressed) do assert(walls.pressed[color], name .. " stale button") end
      for layer = 1, 4 do
        for cell = 0, rules.SHOVEY_CELLS - 1 do
          assert(layers[layer][cell] == view.layers[layer][cell], name .. " layer " .. layer .. " cell " .. cell)
        end
      end
      for _, list in ipairs({ "animated", "objectCells", "boats" }) do
        assert(table.concat(layers[list], " ") == table.concat(view.layers[list], " "), name .. " " .. list)
      end
      for cell = 0, layers.lava and rules.SHOVEY_CELLS - 1 or -1 do
        assert(layers.lava[cell] == view.layers.lava[cell], name .. " lava " .. cell)
      end
      for cell = 0, rules.SHOVEY_CELLS - 1 do assert(walls[cell] == view.walls[cell], name .. " wall " .. cell) end
      layersKept = layersKept + 1
    else
      view.layers = board.layers(view.game, 1, false, view.walls)
    end
    if view.game.won then break end
  end
end
play.save = save
assert(kept > 0 and layersKept > 0)
print("Moves matched new boards", moves, "copies kept", kept, "layers kept", layersKept,
  "button scans spared", reusedButtons)
