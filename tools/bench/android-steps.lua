-- Short physical-device diagnostic. One input per rendered frame, keeping
-- real checkpoint writes. No frame probe, screenshots or per-frame logging.
require("../../conf")
require("../../main")
local player = require("../../game/player")
local play = require("../../game/play/shovey_view")
local guide = require("../../game/guide/guide_view")
local updates = require("../../game/profile/campaign_updates")
local clock = love.timer.getTime
local update, draw, save = love.update, love.draw, play.save
local arrows = { "left", "up", "right", "down" }
local rows, step, warm, saved = {}, 0, 0, 0
local previous, start, acted, updated
function play.save(view)
  local at = clock()
  save(view)
  saved = saved + clock() - at
end
local stages, results, victory, resultFrame = {}, {}, nil, 0
local function measure(module, key, label)
  local original = assert(module[key])
  module[key] = function(...)
    local at = clock()
    local a, b, c = original(...)
    local ms = (clock() - at) * 1000
    if resultFrame == 0 or ms >= 1 then
      stages[#stages+1] = string.format("%s=%.3f", label or key, ms)
    end
    return a, b, c
  end
end
local function traceVictory()
  measure(require("../../game/puzzle/level_replay"), "frames")
  measure(player.completionPath, "action")
  measure(require("../../game/play/shovey_board"), "afterMove")
  measure(guide, "observe")
  measure(require("../../game/play/board_effects"), "record")
  measure(play, "sound")
  measure(player.completionPath, "save")
  measure(player.completionPath, "keepBest")
  measure(player.completionPath, "submit")
  measure(player, "earnedWin")
  measure(player.progressSession.host, "flush", "progressFlush")
  measure(player.levelResultsHost, "flush", "scoreFlush")
  measure(require("../../game/profile/level_results"), "rememberClassic")
  measure(require("../../game/profile/progress"), "ShoveyBoardMark")
  measure(require("../../game/profile/pending_wins"), "add", "queue")
end
-- Keep the provider and result animation running. A stall after the
-- winning input is invisible to the 51-step CSV alone.
local function traceResult()
  local account = require("../../game/profile/account")
  measure(account, "background")
  measure(account, "completions")
  measure(require("../../game/profile/pending_wins"), "pump", "receipts")
  measure(require("../../game/profile/achievements"), "pump", "achievements")
  measure(require("../../game/profile/shared_progress"), "pump", "progress")
  measure(require("../../game/profile/joined_account"), "pump", "adoption")
  measure(require("../../game/play/result_view"), "draw", "card")
end
function love.update(dt)
  if not player.loaded or player.page ~= "play" or warm < 12 or guide.active(player) then
    update(dt)
    return
  end
  if player.game.won then
    assert(step == 51 and player.game.player == 226 and not player.checkpointPending)
    if resultFrame == 0 then
      victory = table.concat(stages, " ")
      traceResult()
    end
    if resultFrame < 100 then
      resultFrame, stages = resultFrame + 1, {}
      start = clock()
      update(dt)
      updated = clock()
      return
    end
    assert(love.filesystem.write("result.csv", table.concat(results, "\n")))
    assert(love.filesystem.write("victory.txt", victory))
    assert(love.filesystem.write("steps.csv", table.concat(rows, "\n")))
    love.event.quit()
    return
  end
  step, saved = step + 1, 0
  local direction = assert(tonumber(player.campaign.solutions[1]:sub(step, step)))
  if step == 51 then traceVictory() end
  start = clock()
  love.keypressed(arrows[(direction + (player.grid.landscape and 3 or 0)) % 4 + 1])
  acted = clock()
  update(dt)
  updated = clock()
  assert(player.game.moves == step and not player.checkpointPending)
end
function love.draw()
  draw()
  local finish = clock()
  if not player.loaded then return end
  if player.page == "title" then
    assert(updates.set(player.campaignUpdates, false))
    love.keypressed("return")
  elseif guide.active(player) then love.keypressed("escape")
  elseif warm < 12 then warm = warm + 1
  elseif start and resultFrame > 0 then
    results[resultFrame] = string.format("%d,%.3f,%.3f,%.3f,%.3f,%s", resultFrame,
      (player.now-player.wonAt)*1000, (updated-start)*1000, (finish-updated)*1000,
      (start-previous)*1000, table.concat(stages, " "))
    previous, start = start, nil
  elseif start then
    rows[step] = string.format("%d,%.3f,%.3f,%.3f,%.3f,%.3f", step, (acted-start)*1000,
      (updated-acted)*1000, saved*1000, (finish-updated)*1000, (start-(previous or start))*1000)
    previous, start = start, nil
  end
end
