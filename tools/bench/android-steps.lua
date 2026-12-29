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
local stages = {}
local function measure(module, key, label)
  local original = assert(module[key])
  module[key] = function(...)
    local at = clock()
    local a, b, c = original(...)
    stages[#stages+1] = string.format("%s=%.3f", label or key, (clock()-at)*1000)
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
function love.update(dt)
  if not player.loaded or player.page ~= "play" or warm < 12 or guide.active(player) then
    update(dt)
    return
  end
  if player.game.won then
    assert(step == 51 and player.game.player == 226 and not player.checkpointPending)
    assert(love.filesystem.write("victory.txt", table.concat(stages, " ")))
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
  elseif start then
    rows[step] = string.format("%d,%.3f,%.3f,%.3f,%.3f,%.3f", step, (acted-start)*1000,
      (updated-acted)*1000, saved*1000, (finish-updated)*1000, (start-(previous or start))*1000)
    previous, start = start, nil
  end
end
