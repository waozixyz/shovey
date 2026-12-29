-- Use the player like a visitor would, to find the functions that a web build
-- should compile. The game reads its files beside the entry, so record from the
-- project folder, on a private display with a profile of its own:
--   echo 'love.update = require("./tools/bench/web-functions")' > record.lua
--   python3 ../../ziran/ziran/tools/compiled-functions.py record.lua --add
require("../../conf")
require("../../main")
local player = require("../../game/player")
local guide = require("../../game/guide/guide_view")
local reward = require("../../game/shop/reward_card")
local arrows = { "left", "up", "right", "down" }
local update = love.update

local function frames(count)
  for _ = 1, count do coroutine.yield() end
end

local function settle()
  for _ = 1, 600 do
    if reward.active(player) or guide.active(player) then love.keypressed("escape")
    elseif not player.slide and not player.edge then return end
    frames(1)
  end
  error("the board did not settle")
end

local visit = coroutine.wrap(function()
  while not player.loaded do frames(1) end
  print("Title")
  frames(240)
  player:open("levels")
  frames(90)
  player:back()
  for level = 1, player.campaign.count do player.progress.completed[level] = true end
  -- Every kind of board: plain, animals, ice, shooters, doors, lava and the finale.
  for level = 1, player.campaign.count, 6 do
    player:play(level)
    print("Level " .. level)
    assert(player.page == "play" and player.game.level == level)
    settle()
    frames(30)
    local route = player.campaign.solutions[level]
    for step = 1, math.min(#route, level == 1 and #route or 24) do
      local action = tonumber(route:sub(step, step))
      if not action or player.game.won or player.game.lost then break end
      love.keypressed(arrows[(action + (player.grid.landscape and 3 or 0)) % 4 + 1])
      frames(1)
      settle()
      frames(4)
    end
    frames(level == 1 and 180 or 10)
    if player.page ~= "title" then player.page, player.history = "title", {} end
    player:invalidateControls()
    frames(5)
  end
  print("Visited every kind of board")
  love.event.quit()
  while true do frames(1) end
end)

return function(dt)
  update(1 / 60)
  visit()
end
