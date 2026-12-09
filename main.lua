local rules = require("./rules")
local engine = require("./engine")
local levels = require("./levels")
local progress = require("./progress")
local controls = require("./controls")
local atlas = require("./sprite_atlas")
local locales = require("./locales")
local theme = require("./shovey_theme")
local orientation = require("./orientation")
local settings = require("./settings")
local title = require("./title")
local play = require("./shovey_view")
local selector = require("./level_select")
local map = require("./world_map_view")
local par = require("./level_par")
local route = require("./world_map_progression")
local collectibles = require("./collectibles")
local book = require("./collectible_book")
local shop = require("./shop_view")
local hintView = require("./hint_view")
local editor = require("./editor/editor_view")
local migration = require("./migration")
local pip = require("./guide_view")
local rewards = require("./rewards")
local secret = require("./secret_travel")

local pages = {
  title = title, play = play, levels = selector, map = map,
  collectibles = book, shop = shop, rewards = shop,
  editor = { draw = editor.home }, editor_levels = { draw = editor.list },
  editor_edit = { draw = editor.draw }, editor_test = { draw = editor.testDraw },
  editor_export = { draw = editor.exportDraw },
  hints = { draw = function(game) play.draw(game); hintView.draw(game) end },
  settings = { draw = function(game) play.draw(game); settings.draw(game) end },
  guide = { draw = function(game) play.draw(game); settings.guide(game) end },
}
local view = {
  now = 0, tickAt = 1, page = "title", cover = 1, coverFrom = 1, coverPosition = 1, coverAt = 0,
  targets = {}, sounds = {}, previews = {}, history = {}, scroll = 0, scrollMax = 0,
}

function view:open(page)
  if not pages[page] or page == self.page then
    return
  end
  self.history[#self.history + 1] = self.page
  self.page = page
  self.gesture, self.pressed = nil, nil
  self.scroll, self.scrollMax = 0, 0
  if page == "map" then
    map.open(self)
  elseif page == "levels" then
    self.focusLevel = math.max(self.game.level, progress.ShoveyHighestUnlocked(self.campaign, self.progress))
  elseif page == "collectibles" then
    collectibles.read()
  elseif page == "shop" or page == "rewards" then
    shop.open(self)
  elseif page == "hints" then
    hintView.open(self)
  elseif page == "editor" then
    editor.open(self)
  end
end

function view:back()
  if (self.page == "shop" or self.page == "rewards") and shop.back(self) then
    return
  end
  if self.page == "play" and self.secretParent then
    self.game, self.secretParent, self.edge, self.secretWonAt = self.secretParent, nil, nil, nil
    self.layers, self.slide = nil, nil
    return
  end
  local previous = table.remove(self.history)
  self.page = previous or "title"
  self.gesture, self.pressed = nil, nil
  self.scroll, self.scrollMax = 0, 0
end

function view:play(number, fromLevels)
  if not progress.ShoveyLevelUnlocked(self.campaign, self.progress, number) then
    return
  end
  if number ~= self.game.level or self.game.won then
    local nextGame = {}
    assert(engine.ShoveyLoad(self.campaign, nextGame, number))
    self.game = nextGame
    self.finale, self.finaleDismissed = nil, nil
    self.secretParent, self.edge, self.secretWonAt = nil, nil, nil
    self.slide, self.layers, self.reward = nil, nil, nil
    self.tickAt = self.now + 1
    play.save(self)
  end
  if fromLevels or self.page == "title" then
    self:open("play")
  elseif self.page ~= "play" then
    self:back()
  end
end

function view:resume()
  if self.game.won and self.game.level == self.campaign.count then
    if self.page == "play" and not self.finaleDismissed then
      self.finaleDismissed = true
    elseif self.page == "levels" then
      self:play(self.campaign.count, true)
    else
      self:open("levels")
    end
  elseif self.game.won and self.game.level < self.campaign.count then
    if route.choice(self.progress, self.game.level, self.campaign.count) then
      self:open("map")
      return
    end
    local nextLevel = route.next(self.progress, self.game.level, self.campaign.count)
    if nextLevel then
      self:play(nextLevel)
    end
  elseif self.page ~= "play" then
    self:open("play")
  end
end

function view:restart()
  local nextGame = {}
  assert(engine.ShoveyLoad(self.campaign, nextGame, self.game.level))
  self.game = nextGame
  self.finale, self.finaleDismissed = nil, nil
  if self.guide then self.guide.level = nil end
  self.slide, self.layers, self.reward = nil, nil, nil
  self.tickAt = self.now + 1
  play.save(self)
end

function view:leaveFinale()
  self.page, self.history = "title", {}
  self.pressed, self.gesture = nil, nil
  self.scroll, self.scrollMax = 0, 0
end

function view:score()
  local level, moves = self.game.level, self.game.moves
  if moves <= 0 then
    return 0, "☆ ☆ ☆"
  end
  local target = par(level, progress.ShoveyBoardMark(self.campaign, level))
  local score = target > 0 and math.floor(1000 * target / math.max(target, moves)) or 0
  if target > 0 and moves <= math.floor(target * 11 / 10) then
    return score, "★ ★ ★"
  elseif target > 0 and moves <= math.floor((target * 3 + 1) / 2) then
    return score, "★ ★ ☆"
  end
  return score, "★ ☆ ☆"
end

function love.load()
  view.saveFailed = not migration.run()
  locales.load()
  local campaignData = assert(love.filesystem.read("levels/approved.json"))
  view.campaign = levels.ReadCampaign(campaignData, love.filesystem.read("levels/secret.json"))
  view.progress, view.game = progress.load(view.campaign, love.filesystem.read)
  view.sheet = atlas.load()
  shop.refresh(view)
  collectibles.read()
  settings.load(view)
  view.rewards = rewards.load()
  local fill = theme.background
  love.graphics.setBackgroundColor(math.floor(fill / 65536) / 255, math.floor(fill / 256) % 256 / 255, fill % 256 / 255)
end

function love.update(dt)
  view.now = view.now + dt
  if view.page == "play" then
    play.update(view)
  elseif view.page == "hints" then
    hintView.update(view)
  elseif view.page == "editor_edit" then
    editor.check(view)
  elseif view.page == "editor_test" then
    editor.update(view)
  end
end

function love.draw()
  view.width, view.height = love.graphics.getDimensions()
  view.landscape = orientation.BoardLandscape(view.width, view.height)
  view.targets = {}
  pages[view.page].draw(view)
end

function love.keypressed(key)
  if view.editor and editor.key(view, key) then
    return
  end
  if view.page == "play" and view.finale and (view.finale.walk or view.finale.wonAt) then
    if view.finale.endAt and (key == "escape" or key == "return" or key == "space") then
      view:leaveFinale()
    elseif key == "escape" and view.finale.walk then
      view:back()
    end
    return
  end
  if key == "escape" then
    if view.page == "play" and pip.active(view) then
      pip.acknowledge(view)
    elseif view.page == "settings" or view.page == "guide" then
      settings.dismiss(view)
    elseif view.page == "title" then
      love.event.quit()
    else
      view:back()
    end
  elseif view.page == "title" then
    if key == "right" then
      title.select(view, 1)
    elseif key == "left" then
      title.select(view, -1)
    elseif key == "return" or key == "space" then
      title.activate(view)
    end
  elseif view.page == "map" then
    map.key(view, key)
  elseif view.page == "play" then
    local direction = controls.GameKeyDirection(key, view.grid and view.grid.landscape or view.landscape)
    if key == "return" and pip.active(view) then
      pip.acknowledge(view)
    elseif view.game.won and (key == "return" or key == "space") then
      view:resume()
    elseif direction >= 0 then
      play.act(view, direction)
    elseif key == "space" then
      play.act(view, -1)
    elseif key == "r" then
      view:restart()
    elseif key == "h" then
      view:open("hints")
    end
  end
end

function love.mousepressed(x, y, button)
  if button ~= 1 then
    return
  end
  view.pointer = { x = x, y = y }
  view.pressed = theme.targetAt(view, x, y)
  if not view.pressed and view.page == "play" and view.grid then
    play.press(view, x, y)
  elseif not view.pressed and (view.page == "editor_edit" or view.page == "editor_test") then
    editor.press(view, x, y)
  end
end

function love.mousereleased(x, y, button)
  local pointer = view.pointer
  if button ~= 1 or not pointer then
    return
  end
  view.pointer = nil
  local pressed = view.pressed
  view.pressed = nil
  if view.page == "title" and math.abs(pointer.x - x) >= 48 then
    title.select(view, x < pointer.x and 1 or -1)
    return
  end
  if pointer.scrolled then
    return
  end
  local target = theme.targetAt(view, x, y)
  if pressed and target and target.x == pressed.x and target.y == pressed.y then
    target.action(x, y)
  elseif view.page == "play" then
    play.release(view, x, y)
  elseif view.page == "editor_edit" or view.page == "editor_test" then
    editor.release(view, x, y)
  end
end

function love.mousemoved(x, y, dx, dy)
  if not view.pointer then
    return
  end
  if view.page == "play" then
    play.move(view, x, y)
  elseif (view.page == "editor_edit" or view.page == "editor_test") and editor.move(view, x, y) then
    return
  elseif view.page == "map" and view.pointer.y >= 56 and view.pointer.y < view.height - 112 and
    (view.pointer.scrolled or math.abs(x - view.pointer.x) + math.abs(y - view.pointer.y) > 6) then
    view.pointer.scrolled = true
    map.pan(view, dx, dy)
  elseif view.scrollMax > 0 and (view.pointer.scrolled or math.abs(y - view.pointer.y) > 6) then
    view.pointer.scrolled = true
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - dy))
  end
end

function love.wheelmoved(x, y)
  if view.page == "title" and y ~= 0 and view.now - view.coverAt > 0.18 then
    title.select(view, y < 0 and 1 or -1)
  elseif view.page == "map" then
    map.pan(view, view.landscape and y * 90 or x * 90, view.landscape and 0 or -y * 90)
  else
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - y * 48))
  end
end

function love.textinput(value)
  editor.textinput(view, value)
end
