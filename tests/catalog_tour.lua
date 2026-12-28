-- Only used by the instrumented player with an isolated save directory.
local progress = require("../game/profile/progress")
local pip = require("../game/guide/guide_view")
local tour = { checked = 0 }

function tour.start(player)
  assert(player.page == "levels")
  -- A fully unlocked fixture still has to load every shipped preview and
  -- dispatch the actual card callback, write a checkpoint and render a board.
  player.progress.unlocked = player.campaign.count
  player.focusLevel = 1
  tour.checked, tour.active, tour.attempts = 0, true, 0
end

function tour.step(player)
  if not tour.active then return end
  local number = tour.checked + 1
  tour.attempts = tour.attempts + 1
  assert(tour.attempts < 50, "Catalog stalled on " .. number)
  if player.page == "levels" then
    if number > player.campaign.count then tour.active = false; return end
    for _, target in ipairs(player.targets) do
      if target.id == "level-" .. number and target.bottom - target.top > 20 then
        local x, y = (target.left + target.right) / 2, (target.top + target.bottom) / 2
        love.mousepressed(x, y, 1, true)
        love.mousereleased(x, y, 1, true, 1)
        assert(player.page == "play" and player.game.level == number, "Wrong card " .. number)
        return
      end
    end
    love.wheelmoved(0, -1)
    return
  end
  assert(player.page == "play" and player.game.level == number and player.grid, "Missing board " .. number)
  if pip.active(player) then love.keypressed("escape"); return end
  local data = assert(love.filesystem.read("local.campaign"))
  local state, saved = progress.ShoveyCampaignRestore(player.campaign, data)
  assert(state and saved.level == number and saved.player == player.game.player, "Wrong save " .. number)
  love.keypressed("escape")
  assert(player.page == "levels", "Back failed on " .. number)
  tour.checked, tour.attempts = number, 0
end

return tour
