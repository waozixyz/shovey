-- Play the bundled campaign from a new profile using the player's input handlers.
require("../conf")
require("../main")
local player = require("../game/player")
local guide = require("../game/guide/guide_view")
local reward = require("../game/shop/reward_card")
local rules = require("../game/puzzle/rules")
local replay = require("../game/puzzle/level_replay")
local secret = require("../game/play/secret_travel")
local room = require("../game/puzzle/levels").CHEST_LEVEL
local approach = "00000333313233303233311112230103333311112223001033333300100010t"
local android = love.system.getOS() == "Android"
local web = love.system.getOS() == "Web"
local finished = false
local records = {}
local function report(message)
  print(message)
  if android then
    records[#records + 1] = message
    assert(love.filesystem.write("campaign-report.txt", table.concat(records, "\n")))
  end
end
local expected, chestWon, entering, sailing
local draw, update = love.draw, love.update
local arrows = { "left", "up", "right", "down" }
local level, step, waits = 1, 1, 0
local blocked
function love.update(dt)
  if not player.loaded then update(dt); return end
  -- Supply the route's explicit waits, independent of the renderer's frame rate.
  -- Once it is over, the last records sync in real time.
  if finished then update(dt); return end
  update(player.slide and 0.08 or (player.edge or player.leaving or player.game.won) and 0.25 or 0.001)
end
local function move(direction)
  love.keypressed(arrows[(direction + (player.grid.landscape and 3 or 0)) % 4 + 1])
end
local function play()
  -- A browser fades the old page out before it opens the next board.
  if finished or not player.loaded or player.leaving then return end
  if player.staging then
    -- Keys pressed before a board shows do nothing.
    local game, moves = player.game, player.game.moves
    for _, key in ipairs({ "left", "up", "right", "down", "space", "r" }) do love.keypressed(key) end
    assert(player.game == game and game.moves == moves and not player.slide, "played " .. level .. " before it showed")
    return
  end
  waits = waits + 1
  -- A phone paints the voyage home in many more frames than a computer.
  if waits >= (sailing and 600 or 100) then
    local tip = guide.active(player) and player.guide.next
    error("stalled at " .. level .. "/" .. step .. " on " .. player.page .. (tip and ", tip " .. tip or "") ..
      (player.slide and ", sliding " .. player.slide.index .. "/" .. #player.slide.frames .. " due in " .. player.slide.at - player.now or "") .. (player.edge and ", at the edge" or "") ..
      (blocked and ", waiting for an obstacle: " .. blocked or "") .. (player.game.won and ", won" or "") ..
      (player.saveDue and ", save due" or "") .. (player.proofDue and ", route due" or "") ..
      (player.stepRest and ", step unfinished" or "") .. (player.painting and ", card unfinished" or "") ..
      (player.resultGame == player.game and ", card at " .. player.now - player.resultAt or ""))
  end
  if reward.active(player) then love.keypressed("escape"); return end
  if player.page == "title" then
    assert(level == 1 and player.campaign.count == 175, "unexpected title or campaign length")
    if web and love.system.getURLParameter("verify") then
      for i = 1, player.campaign.count do
        assert(player.progress.completed[i], "lost progress after reload at " .. i)
      end
      report("Restored campaign after reload")
      finished = true
      return
    end
    if android or web then
      assert(require("../game/profile/campaign_updates").set(player.campaignUpdates, false))
      report("Started offline campaign")
    end
    love.keypressed("return")
    return
  end
  if level == room and chestWon and player.game.level == secret.CHEST_PARENT_LEVEL then
    level, step, waits, expected = player.game.level, 1, 0, nil
    love.keypressed("r")
    return
  end
  assert(player.page == "play" and player.game.level == level, "wrong level " .. level)
  if web and player.offerControls and not player.controlsChosen then
    for _, target in ipairs(player.targets) do
      if target.id == "Swipe and tap" then
        local x, y = target.x + target.width / 2, target.y + target.height / 2
        love.mousepressed(x, y, 1, true)
        love.mousereleased(x, y, 1, true, 1)
        return
      end
    end
    error("missing control choice")
  end
  if guide.active(player) then love.keypressed("escape"); return end
  if player.slide or player.edge then return end
  -- Fixed boards cannot move between inputs. Catch an extra or missed step
  -- immediately, including between batches and after the last slide frame.
  local fixed = player.game.noAnimals and player.game.noBlocks and level ~= player.campaign.count
  if fixed and expected and (expected.player ~= player.game.player or expected.moves ~= player.game.moves) then
    error("diverged at " .. level .. "/" .. step .. " expected cell=" .. expected.player .. " moves=" .. expected.moves)
  end
  local route = player.campaign.solutions[level]
  assert(not player.game.lost, "lost at " .. level .. "/" .. step)
  if level == secret.CHEST_PARENT_LEVEL and not chestWon then
    -- Walk to the beach, cross the left edge and return via the chest win.
    route = approach
    local probe = rules.ShoveyCopy(player.game)
    if probe.player % rules.SHOVEY_WIDTH == 1 then rules.ShoveyMove(probe, 0) end
    if entering or secret.edge(player.campaign, probe, nil, 0) then
      entering = true
      move(0)
      if player.game.level == room then level, step, waits, expected = room, 1, 0, nil end
      return
    end
  end
  if player.game.won then
    if level == room then
      if not chestWon then report("Completed level 29a in " .. player.game.moves .. " moves") end
      chestWon = true
      return
    end
    for _, target in ipairs(player.targets) do
      if sailing and target.id == "leave-finale" then
        love.keypressed("return")
        assert(player.page == "title" and chestWon, "incomplete campaign or finale")
        report("Completed campaign and returned to title")
        if web then finished = true else love.event.quit() end
        return
      end
      if not sailing and target.id == "Next" then
        report("Completed level " .. level .. " in " .. player.game.moves .. " moves")
        love.keypressed("return")
        if level == player.campaign.count then sailing, waits = true, 0; return end
        expected = nil
        level, step, waits = level + 1, 1, 0
        return
      end
    end
    return
  end
  if player.finale and (player.finale.walk or player.finale.beside) then update(0.2); return end
  assert(step <= #route, "route ended at " .. level .. "/" .. step)
  local action = route:sub(step, step)
  -- Predict the intended landing without changing the live game. Wait for wandering animals.
  expected = expected or rules.ShoveyCopy(player.game)
  -- Only a moving obstacle needs a speculative branch that can be discarded.
  local nextState = fixed and expected or rules.ShoveyCopy(expected)
  replay.action(nextState, action)
  if not fixed and tonumber(action) then
    local trial = rules.ShoveyCopy(player.game)
    replay.action(trial, action)
    blocked = trial.player ~= nextState.player and trial.player .. " instead of " .. nextState.player
    if blocked then update(0.25); return end
  end
  expected = nextState
  if action == "t" then update(1)
  elseif action == "f" then love.keypressed("space")
  else move(tonumber(action)) end
  step, waits = step + 1, 0
  return true
end
function love.draw()
  draw()
  -- Batch ordinary moves, always drawing transitions and results.
  for _ = 1, 16 do
    local ok, moved = pcall(play)
    if not ok then
      report("Failed " .. tostring(moved) .. " cell=" .. player.game.player .. " moves=" .. player.game.moves)
      if web then finished = true; return end
      os.exit(1)
    end
    if not moved or player.slide or player.game.won then return end
    update(0.001)
  end
end
