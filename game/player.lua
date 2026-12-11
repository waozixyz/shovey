local rules = require("./puzzle/rules")
local engine = require("./puzzle/engine")
local levels = require("./puzzle/levels")
local progress = require("./profile/progress")
local controls = require("./play/controls")
local levelChange = require("./play/level_change")
local atlas = require("./ui/sprite_atlas")
local locales = require("./i18n/locales")
local theme = require("./ui/shovey_theme")
local orientation = require("./ui/orientation")
local settings = require("./ui/settings")
local title = require("./ui/title")
local profile = require("./profile/entity_profile")
local play = require("./play/shovey_view")
local selector = require("./map/level_select")
local map = require("./map/world_map_view")
local par = require("./puzzle/level_par")
local route = require("./map/world_map_progression")
local collectibles = require("./shop/collectibles")
local book = require("./shop/collectible_book")
local shop = require("./shop/shop_view")
local hintView = require("./guide/hint_view")
local editor = require("./editor/editor_view")
local migration = require("./profile/migration")
local pip = require("./guide/guide_view")
local rewards = require("./shop/rewards")
local secret = require("./map/secret_travel")
local island
local ui = require("ziran/love/ui")

local pages = {
  title = title, play = play, levels = selector, map = map,
  collectibles = book, shop = shop, rewards = shop,
  editor = { draw = editor.home }, editor_levels = { draw = editor.list },
  editor_edit = { draw = editor.draw }, editor_test = { draw = editor.testDraw },
  editor_export = { draw = editor.exportDraw },
  hints = { draw = function(game) play.draw(game); hintView.draw(game) end },
  settings = { draw = function(game) play.draw(game); settings.draw(game) end },
  guide = { draw = function(game) play.draw(game); settings.guide(game) end },
  profile = { draw = function(game) title.draw(game); profile.draw(game) end },
}
local view = {
  now = 0, tickAt = 1, page = "title", cover = 1, coverFrom = 1, coverPosition = 1, coverAt = 0,
  targets = {}, sounds = {}, previews = {}, history = {}, scroll = 0, scrollMax = 0,
}

-- Private editions attach their separately built Island implementation.
-- The public player never imports private source, even in a developer checkout.
function view:installIsland(app)
  assert(not island, "Island is already attached")
  island, self.islandApp = app, app
  pages.island = { draw = app.draw }
end

function view:cancelPointer()
  if self.editor then editor.cancelPointer(self) end
  self.pointer, self.gesture = nil, nil
end

function view:invalidateControls()
  self:cancelPointer()
  self.targets, self.scrollArea = {}, nil
end

function view:open(page)
  if not pages[page] or page == self.page then
    return
  end
  self.history[#self.history + 1] = self.page
  self.page = page
  self:invalidateControls()
  self.scroll, self.scrollMax = 0, 0
  if page == "map" then
    map.open(self)
  elseif page == "levels" then
    self.focusLevel = selector.focus(self.playedLevel,
      progress.ShoveyHighestUnlocked(self.campaign, self.progress), self.campaign.count)
  elseif page == "collectibles" then
    collectibles.read()
  elseif page == "shop" or page == "rewards" then
    shop.open(self)
  elseif page == "hints" then
    hintView.open(self)
  elseif page == "editor" then
    editor.open(self)
  elseif page == "profile" then
    profile.open()
  elseif page == "island" then
    island.open(self)
  end
end

function view:back()
  if self.page == "profile" then
    profile.close()
  end
  if (self.page == "shop" or self.page == "rewards") and shop.back(self) then
    self:invalidateControls()
    return
  end
  if self.page == "island" and island.back(self) then
    self:invalidateControls()
    return
  end
  if self.page == "play" and self.secretParent then
    self:invalidateControls()
    self.game, self.secretParent, self.edge, self.secretWonAt = self.secretParent, nil, nil, nil
    self.layers, self.slide, self.effects = nil, nil, nil
    self.enteredAt = self.now
    return
  end
  local previous = table.remove(self.history)
  self.page = previous or "title"
  self:invalidateControls()
  self.scroll, self.scrollMax = 0, 0
end

function view:play(number, fromLevels)
  if not progress.ShoveyLevelUnlocked(self.campaign, self.progress, number) then
    return
  end
  self.playedLevel = number
  if number ~= self.game.level or self.game.won then
    self:invalidateControls()
    local nextGame = {}
    assert(engine.ShoveyLoad(self.campaign, nextGame, number))
    self.game = nextGame
    self.finale, self.finaleDismissed = nil, nil
    self.secretParent, self.edge, self.secretWonAt = nil, nil, nil
    self.wonAt, self.enteredAt = nil, self.now
    self.slide, self.layers, self.reward, self.effects = nil, nil, nil, nil
    self.tickAt = self.now + 1
    play.save(self)
  end
  if fromLevels or self.page == "title" then
    self:open("play")
  elseif self.page ~= "play" then
    self:back()
  end
end

function view:latestLevel()
  local game = self.game
  local selected = self.playedLevel == game.level and progress.ShoveyLevelUnlocked(self.campaign, self.progress, game.level)
  if not game.won and (selected or (game.moves > 0 and not game.lost)) then
    return game.level
  end
  return progress.ShoveyHighestUnlocked(self.campaign, self.progress)
end

function view:openLatest()
  if self.game.won and self.game.level == self.campaign.count and not self.finaleDismissed then
    self:open("play")
    return
  end
  progress.ShoveyRecordWin(self.campaign, self.progress, self.game)
  if self.game.won and route.choice(self.progress, self.game.level, self.campaign.count) then
    self:open("map")
    return
  end
  local number = self:latestLevel()
  if self.game.level == number and self.game.lost and self.playedLevel ~= number then
    self:restart()
  end
  self:play(number, self.page == "levels")
end

function view:resume()
  if self.secretParent then return end
  if self.page == "title" or (self.page == "levels" and self.game.level ~= self.campaign.count) then
    self:openLatest()
    return
  end
  if self.game.won and self.game.level == self.campaign.count then
    if self.page == "play" and not self.finaleDismissed then
      self.finaleDismissed = true
    elseif self.page == "levels" then
      self:play(self.campaign.count, true)
    else
      self:open("levels")
    end
  elseif self.game.won and self.game.level < self.campaign.count then
    if self.page == "play" then
      if self.slide or not levelChange.continues(levelChange.elapsed(self.now, self.wonAt)) then return end
    end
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
  self:invalidateControls()
  local nextGame = {}
  assert(engine.ShoveyLoad(self.campaign, nextGame, self.game.level))
  self.game = nextGame
  self.finale, self.finaleDismissed = nil, nil
  self.wonAt, self.enteredAt = nil, nil
  if self.guide then self.guide.level = nil end
  self.slide, self.layers, self.reward, self.effects = nil, nil, nil, nil
  self.tickAt = self.now + 1
  play.save(self)
end

function view:leaveFinale()
  self.page, self.history = "title", {}
  self:invalidateControls()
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

function view.load()
  if love.mouse.isCursorSupported() then
    view.handCursor, view.handActive = love.mouse.getSystemCursor("hand"), false
  end
  local campaignData = assert(love.filesystem.read("levels/approved.json"))
  view.campaign = levels.ReadCampaign(campaignData, love.filesystem.read("levels/secret.json"))
  if os.getenv("SHOVEY_VERIFY_ROUTES") == "1" then
    require("./puzzle/level_replay").verifyCampaign(view.campaign)
    love.event.quit()
    return
  end
  view.saveFailed = not migration.run()
  locales.load()
  view.progress, view.game, view.playedLevel = progress.load(view.campaign, love.filesystem.read)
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
  elseif view.page == "island" then
    island.update(view)
  end
end

function love.draw()
  view.width, view.height = love.graphics.getDimensions()
  view.landscape = orientation.BoardLandscape(view.width, view.height)
  view.targets, view.scrollArea, view.padHover = {}, nil, false
  pages[view.page].draw(view)
  theme.buttonFeedback(view)
end

function love.keypressed(key)
  if view.page == "profile" then
    profile.key(view, key)
    return
  end
  if view.editor and editor.key(view, key) then
    return
  end
  if view.page == "island" then
    island.key(view, key)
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

function love.focus(focused)
  if not focused then
    view:cancelPointer()
    view.mouseX, view.mouseY = nil, nil
  end
end

function love.mousefocus(inside)
  if inside then
    view.mouseX, view.mouseY = love.mouse.getPosition()
  else
    view.mouseX, view.mouseY = nil, nil
  end
end

function love.resize()
  view:invalidateControls()
end

function love.mousepressed(x, y, button, istouch)
  view.mouseX, view.mouseY = x, y
  if view.page == "profile" and not view.pointer and not theme.targetAt(view, x, y) then
    if ui.mousepressed(x, y, button, istouch) then
      view.pointer = { x = x, y = y, ui = true }
    end
    return
  end
  if button ~= 1 or view.pointer then return end
  local target = theme.targetAt(view, x, y)
  view.pointer = { x = x, y = y, target = target }
  if target then return end
  if view.page == "play" and view.grid then
    play.press(view, x, y)
  elseif view.page == "editor_edit" or view.page == "editor_test" then
    editor.press(view, x, y)
  elseif view.page == "island" then
    island.press(view, x, y)
  end
end

function love.mousereleased(x, y, button, istouch)
  view.mouseX, view.mouseY = x, y
  local pointer = view.pointer
  if pointer and pointer.ui then
    view.pointer = nil
    if ui.isOpen() then ui.mousereleased(x, y, button, istouch) end
    return
  end
  if button ~= 1 or not pointer then return end
  view.pointer = nil
  if view.page == "title" and math.abs(pointer.x - x) >= 48 and
      math.abs(pointer.x - x) > math.abs(pointer.y - y) then
    title.select(view, x < pointer.x and 1 or -1)
    return
  end
  if pointer.scrolled then return end
  if pointer.target then
    local target = theme.targetAt(view, x, y)
    if theme.sameTarget(pointer.target, target) then target.action(x, y) end
  elseif view.page == "play" then
    play.release(view, x, y)
  elseif view.page == "editor_edit" or view.page == "editor_test" then
    editor.release(view, x, y)
  elseif view.page == "island" then
    island.release(view, x, y)
  end
end

function love.mousemoved(x, y, dx, dy, istouch)
  view.mouseX, view.mouseY = x, y
  local pointer = view.pointer
  if view.page == "profile" and not (pointer and pointer.target) then
    ui.mousemoved(x, y, dx, dy, istouch)
    return
  end
  if not pointer then return end
  if view.page == "play" and not pointer.target then
    play.move(view, x, y)
  elseif (view.page == "editor_edit" or view.page == "editor_test") and editor.move(view, x, y) then
    return
  elseif view.page == "map" and pointer.y >= 56 and pointer.y < view.height - 112 and
    (pointer.scrolled or math.abs(x - pointer.x) + math.abs(y - pointer.y) > 6) then
    pointer.scrolled = true
    map.pan(view, dx, dy)
  elseif view.page == "island" and view.island.selector and pointer.y < view.height - 88 and
    (pointer.scrolled or math.abs(x - pointer.x) + math.abs(y - pointer.y) > 6) then
    pointer.scrolled = true
    island.pan(view, dx, dy)
  elseif view.page == "island" and not pointer.target and not view.island.book and island.move(view, x, y) then
    return
  elseif view.scrollMax > 0 and theme.inside(view.scrollArea, pointer.x, pointer.y) and
      (pointer.scrolled or math.abs(y - pointer.y) > 6) then
    pointer.scrolled = true
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - dy))
  end
end

function love.wheelmoved(x, y)
  if y == 0 and x == 0 then return end
  if view.page == "profile" then
    ui.wheelmoved(x, y)
    return
  end
  if view.page == "title" and y ~= 0 and view.now - view.coverAt > 0.18 then
    title.select(view, y < 0 and 1 or -1)
  elseif view.page == "map" then
    if view.pointer then view.pointer.scrolled = true end
    map.pan(view, view.landscape and y * 90 or x * 90, view.landscape and 0 or -y * 90)
  elseif view.page == "island" and not view.island.book then
    if view.pointer then view.pointer.scrolled = true end
    island.wheel(view, y)
  elseif view.scrollMax > 0 then
    if view.pointer then view.pointer.scrolled = true end
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - y * 48))
  end
end

function love.textinput(value)
  if view.page == "profile" then
    ui.textinput(value)
    return
  end
  editor.textinput(view, value)
end

return view
