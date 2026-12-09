local rules = require("./rules")
local board = require("./shovey_board")
local replay = require("./level_replay")
local controls = require("./controls")
local progress = require("./progress")
local coins = require("./completion_coins")
local theme = require("./shovey_theme")
local text = require("./locales").text
local orientation = require("./orientation")
local atlas = require("./sprite_atlas")
local collectibles = require("./collectibles")
local book = require("./collectible_book")
local shop = require("./shop_state")
local hints = require("./hints")
local play = {}
local SLIDE_SECONDS = 0.06
local audio = { "push", "pit", "goal", "pickup", "door", "teleport", "shot", "won", "lost" }
local art = "assets/shovey/controls/"

function play.sound(view, event)
  if event > 0 and not view.muted then
    local source = view.sounds[event]
    if not source then
      source = love.audio.newSource("assets/shovey/sounds/" .. audio[event] .. ".wav", "static")
      view.sounds[event] = source
    end
    if view.sound then
      view.sound:stop()
    end
    source:play()
    view.sound = source
  end
end

function play.save(view)
  local game = view.game
  if game.won and game.level < view.campaign.count and not view.progress.completed[game.level] then
    local award = coins.award(game.level)
    if award == nil then
      view.saveFailed = true
      return
    end
    if award > 0 then
      view.reward = award
      view.coins = shop.balance()
    end
  end
  progress.ShoveyRecordWin(view.campaign, view.progress, game)
  view.saveFailed = not love.filesystem.write("local.campaign", progress.ShoveyCampaignSave(view.campaign, view.progress, game))
end

function play.act(view, direction)
  local game = view.game
  if view.page ~= "play" or view.slide or game.won or game.lost then
    return
  end
  local before = rules.ShoveyCopy(game)
  local frames, changed = replay.frames(game, direction)
  view.game = frames[1]
  view.layers = nil
  if #frames > 1 then
    view.slide = { frames = frames, index = 2, at = view.now + SLIDE_SECONDS }
  end
  if changed then
    play.sound(view, rules.ShoveyEvent(before, frames[#frames]))
    if not view.slide then
      play.save(view)
    end
  end
end

function play.update(view)
  local slide = view.slide
  if slide and view.now >= slide.at then
    view.game = slide.frames[slide.index]
    view.layers = nil
    slide.index = slide.index + 1
    slide.at = view.now + SLIDE_SECONDS
    if slide.index > #slide.frames then
      view.slide = nil
      play.save(view)
    end
  end
  if not view.slide and view.now >= view.tickAt then
    rules.ShoveyBlocksTick(view.game)
    view.layers = nil
    view.tickAt = view.now + 1
  end
  if not view.game.lost then
    local index = collectibles.available(view.game.level)
    local item = collectibles.items[index]
    if item and view.game.player == item.cell then
      view.pendingCollectible = index
    end
    if view.hintFloorLevel ~= view.game.level then
      view.hintFloorLevel = view.game.level
      view.hintFloor = hints.floor(view.campaign, view.game.level)
    end
    if view.hintFloor == view.game.player and not shop.hintFound(view.game.level) and shop.hintReward(view.game.level) then
      view.hintFoundAt = view.now
    end
  end
  if view.pendingCollectible then
    local result = collectibles.record(view.pendingCollectible)
    if result == 1 then
      view.collectible, view.collectibleAt = view.pendingCollectible, view.now
      play.sound(view, 4)
    end
    if result >= 0 then
      view.pendingCollectible = nil
    end
  end
  local gesture = view.gesture
  if gesture and gesture.direction and view.now >= gesture.nextStep then
    play.act(view, gesture.direction)
    gesture.nextStep = view.now + controls.REPEAT_SECONDS
  end
end

local function padDirection(view, x, y)
  local pad = view.padBounds
  if pad and x >= pad.x and x < pad.x + pad.size and y >= pad.y and y < pad.y + pad.size then
    local dx, dy = x - pad.x - pad.size / 2, y - pad.y - pad.size / 2
    return orientation.BoardEngineDirection(controls.TouchDirection(dx, dy, pad.size / 6), view.grid.landscape)
  end
  return -1
end

function play.press(view, x, y)
  if y < 52 or view.game.won or view.game.lost then
    return
  end
  local gesture = { x = x, y = y, nextStep = view.now }
  view.gesture = gesture
  if view.pad then
    local direction = padDirection(view, x, y)
    if direction >= 0 then
      gesture.direction = direction
      gesture.nextStep = view.now + controls.REPEAT_SECONDS
      play.act(view, direction)
    end
  end
end

function play.move(view, x, y)
  local gesture = view.gesture
  if gesture and not view.pad then
    local direction = controls.drag(gesture, view.grid, x, y, view.now)
    if direction >= 0 then
      play.act(view, direction)
    end
  end
end

function play.release(view, x, y)
  local gesture = view.gesture
  view.gesture = nil
  if gesture and not view.pad and not gesture.swiped then
    local direction, fire = controls.tap(view.grid, view.game.player, x, y)
    if direction >= 0 or fire then
      play.act(view, direction)
    end
  end
end

local function drawPad(view)
  local size = math.min(154, math.min(view.width, view.height - 52) * 0.4)
  local x, y = 16, view.height - size - 16
  view.padBounds = { x = x, y = y, size = size }
  local unit = size / 3
  local arms = { { 0, 1, "‹" }, { 1, 0, "⌃" }, { 2, 1, "›" }, { 1, 2, "⌄" } }
  for _, arm in ipairs(arms) do
    local left, top = x + unit * arm[1], y + unit * arm[2]
    theme.box(left, top, unit, unit, 0x282e2d, 0xffe296, 8, 0.78)
    theme.text(arm[3], left, top, unit, unit, 24, "center", 0xffedb5)
  end
end

local function drawResult(view)
  local width, height = view.width, view.height
  local middle = height / 2
  local label = tostring(view.game.level)
  local caption = string.gsub(text("shovey_result_complete"), "%%", label)
  theme.hit(view, 0, 0, width, height, function() view:resume() end)
  theme.icon(view, 16, 16, 48, art .. "levels.png", function() view:open("levels") end, true)
  theme.text(caption, 16, middle - 140, width - 32, 64, 28)
  local score, stars = view:score()
  theme.text(stars, 16, middle - 64, width - 32, 56, 40, "center", 0xb77716)
  theme.text(text("shovey_result_score") .. " · " .. score .. " / 1000", 16, middle, width - 32, 32, 22)
  theme.text(text("shovey_result_moves") .. " · " .. view.game.moves, 16, middle + 34, width - 32, 28, 18)
  if view.reward then
    theme.art("assets/shovey/shop/coins.png", width / 2 - 30, middle + 64, 24, 30)
    theme.text(text("shovey_completion_coins"), width / 2 - 2, middle + 64, 44, 30, 18, "left")
  end
  theme.action(view, width / 2 - 100, middle + 100, 200, 52, text("shovey_next"), function() view:resume() end, true)
end

function play.draw(view)
  local width, height = view.width, view.height
  local game = view.game
  if game.won and not view.slide then
    drawResult(view)
    return
  end
  theme.header(view, 52, "", function() view:back() end)
  theme.icon(view, 56, 4, 44, "assets/shovey/shop/book.png", function() view:open("collectibles") end, true)
  theme.icon(view, width - 156, 4, 44, art .. "restart.png", function() view:restart() end, true)
  theme.icon(view, width - 104, 4, 44, art .. "hint.png", function() view:open("hints") end, true)
  local hintCount = shop.hintFree(game.level) + shop.hintBank()
  theme.text(tostring(hintCount), width - 81, 29, 19, 15, 12, "right")
  theme.icon(view, width - 52, 4, 44, "assets/shovey/shop/settings.png", function() view:open("settings") end, true)
  local landscape = orientation.BoardLandscape(width - 16, height - 60)
  view.grid = board.layout(8, 52, width - 16, height - 60, landscape, true)
  local phase = math.floor(view.now * 10)
  if not view.layers or phase ~= view.boardPhase or landscape ~= view.boardLandscape then
    view.layers = board.layers(game, view.now, landscape)
    view.boardPhase, view.boardLandscape = phase, landscape
  end
  board.draw(view.sheet, game, view.grid, view.layers, view.skin or 0, true)
  local hint = view.hint
  if hint and hint.accepted and not hint.departed and hint.target.level == game.level then
    if not hints.same(hint.target, game, true) then
      hint.departed = true
    elseif not hint.restart and hint.focus and hint.focus >= 0 then
      local x, y = board.cellPosition(view.grid, hint.focus)
      local size = view.grid.cell
      local pulse = 0.5 + 0.5 * math.sin(view.now * 5)
      theme.box(x - 2, y - 2, size + 4, size + 4, 0xffe066, nil, 4, 0.23 + 0.17 * pulse)
      theme.color(0xffe066, 0.6 + 0.4 * pulse)
      love.graphics.rectangle("line", x, y, size, size, 4)
    end
  end
  if view.hintFloor and view.hintFloorLevel == game.level and not shop.hintFound(game.level) and
    game.objects[view.hintFloor] == 0 then
    local x, y = board.cellPosition(view.grid, view.hintFloor)
    local size = view.grid.cell
    theme.art(art .. "hint.png", x + size * 0.17, y + size * 0.17, size * 0.66, size * 0.66)
  end
  local index = collectibles.available(game.level)
  local item = collectibles.items[index]
  if item and index ~= view.pendingCollectible and item.cell ~= game.player and game.objects[item.cell] == 0 and
    not rules.ShoveySolidDecor(game.decorations[item.cell]) and rules.ShoveyFloorAllows(game, item.cell, 10) then
    local x, y = board.cellPosition(view.grid, item.cell)
    local size = view.grid.cell
    local inset = size * 0.12
    local bob = math.sin(view.now * 3) * size * 0.05
    theme.art(item.icon, x + inset, y + inset + bob, size - inset * 2, size - inset * 2)
  end
  if game.lost then
    view.targets = {}
    theme.box(0, 0, width, height, 0x0c1819, nil, nil, 0.52)
    local card = math.min(width - 24, 308)
    local x, y = (width - card) / 2, (height - 120) / 2
    theme.box(x, y, card, 120, theme.background, theme.border, 15)
    theme.text(text("shovey_lost"), x + 12, y + 9, card - 24, 49, 20)
    theme.action(view, x + 16, y + 62, card - 32, 43, text("shovey_restart"), function() view:restart() end)
  elseif view.pad then
    drawPad(view)
  end
  if not game.lost and bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0 then
    local size = math.min(104, math.max(64, math.min(width, height) * 0.17))
    local x, y = width - size - 16, height - size - 16
    local pulse = 0.5 + 0.5 * math.sin(view.now * 4)
    theme.color(0xffe296, (40 + 50 * pulse) / 255)
    love.graphics.circle("fill", x + size / 2, y + size / 2, size * (0.58 + 0.06 * pulse))
    theme.box(x, y, size, size, 0x282e2d, 0xffe296, size / 2, 0.78)
    love.graphics.setColor(1, 1, 1, 1)
    atlas.draw(view.sheet, "shot", landscape, x - size * 0.184, y - size * 0.222, size * 1.25, size * 1.25)
    theme.hit(view, x, y, size, size, function() play.act(view, -1) end)
  end
  if view.saveFailed then
    theme.text(text("shovey_save_failed"), 16, height - 28, width - 32, 24, 14)
  end
  book.toast(view)
  if view.hintFoundAt and view.now - view.hintFoundAt < 2.6 then
    theme.text("+1 " .. text("shovey_hint"), 12, 54, width - 24, 44, 20)
  end
end

return play
