local rewardCard = require("./shop/reward_card")
local shared = require("./profile/shared_progress")
local localRecords = require("./profile/local_records")
local storage = require("./shop/storage")
local levelResults = require("./profile/level_results")
local bestMoves = require("./profile/best_moves")
local account = require("./profile/account")
local rules = require("./puzzle/rules")
local engine = require("./puzzle/engine")
local levels = require("./puzzle/levels")
local progress = require("./profile/progress")
local campaignUpdates = require("./profile/campaign_updates")
local levelUpdatesQuestion = require("./ui/level_updates_question")
local controls = require("./play/controls")
local levelChange = require("./play/level_change")
local resultView = require("./play/result_view")
local completionPath = require("./play/completion_path")
local pendingWins = require("./profile/pending_wins")
local levelReplay = require("./play/level_replay")
local atlas = require("./ui/sprite_atlas")
local locales = require("./i18n/locales")
local theme = require("./ui/shovey_theme")
local orientation = require("./ui/orientation")
local settings = require("./ui/settings")
local title = require("./ui/title")
local profile = require("./profile/entity_profile")
local achievements = require("./profile/achievements")
local play = require("./play/shovey_view")
local selector = require("./ui/level_select")
local collectibles = require("./shop/collectibles")
local book = require("./shop/collectible_book")
local shop = require("./shop/shop_view")
local wallet = require("./shop/shop_state")
local coinRecords = require("./shop/coin_records")
local joinedAccount = require("./profile/joined_account")
local chestReminder = require("./shop/chest_reminder")
local hintView = require("./guide/hint_view")
local editor
local migration = require("./profile/migration")
local pip = require("./guide/guide_view")
local rewards = require("./shop/rewards")
local secret = require("./play/secret_travel")
local island
local ui

local pages = {
  title = title, play = play, levels = selector,
  collectibles = book, shop = shop, rewards = shop,
  hints = { draw = function(game) play.draw(game); hintView.draw(game) end },
  settings = { draw = function(game) play.draw(game); settings.draw(game) end },
  guide = { draw = function(game) play.draw(game); settings.guide(game) end },
  profile = profile, achievements = require("./profile/award_view"),
}
local view = {
  edition = "direct", now = 0, tickAt = 1, page = "title",
  targets = {}, sounds = {}, previews = {}, history = {}, scroll = 0, scrollMax = 0,
}

-- Private editions attach their separately built Island implementation.
-- The public player never imports private source, even in a developer checkout.
function view:installEntity(provider, uiProvider, platform)
  assert(not self.loaded and provider and uiProvider, "Entity must be attached before loading Shovey")
  self.entityProvider, self.platform, ui = provider, platform, uiProvider
  profile.install(provider, uiProvider)
end

-- Only the separate editor host and its UI probes register editor routes.
function view:installEditor(provider)
  assert(not editor and not self.loaded and provider)
  editor = provider
  pages.editor = { draw = editor.home }
  pages.editor_levels = { draw = editor.list }
  pages.editor_edit = { draw = editor.draw }
  pages.editor_test = { draw = editor.testDraw }
  pages.editor_hints = { draw = function(game) editor.testDraw(game); hintView.draw(game, game.editor.test) end }
  pages.editor_export = { draw = editor.exportDraw }
  pages.editor_collections = { draw = editor.collectionsDraw }
  pages.editor_explore = { draw = editor.exploreDraw }
  pages.editor_import = { draw = editor.importDraw }
end

function view:installIsland(app)
  assert(not island, "Island is already attached")
  island, self.islandApp = app, app
  pages.island = { draw = app.draw }
end

function view:cancelPointer()
  if self.editor then editor.cancelPointer(self) end
  self.pointer, self.gesture, self.levelVelocity = nil, nil, nil
end

function view:invalidateControls()
  self:cancelPointer()
  self.targets, self.scrollArea = {}, nil
end

function view:open(page, section, invitation)
  if not pages[page] or page == self.page then
    return
  end
  if self.mini and page ~= "play" and page ~= "levels" then return end
  if page == "island" and not island.open(self) then return end
  if self.page == "shop" and page == "profile" and section == "buy-dew" then
    -- Checkout replaces the shop so closing it returns straight to the game.
    self.shopTab, self.shopPosition = "coins", nil
  else
    if self.page == "shop" then self.shopPosition = self.scroll end
    self.history[#self.history + 1] = self.page
  end
  self.page = page
  self:invalidateControls()
  self.scroll, self.scrollMax = 0, 0
  if page == "levels" then
    self.focusLevel = selector.focus(self.playedLevel,
      progress.ShoveyHighestUnlocked(self.campaign, self.progress), self.campaign.count)
  elseif page == "collectibles" then
    collectibles.read()
  elseif page == "shop" or page == "rewards" then
    shop.open(self)
  elseif page == "hints" then
    hintView.open(self)
  elseif page == "editor_hints" then
    hintView.open(self.editor.test)
  elseif page == "editor" then
    editor.open(self)
  elseif page == "profile" then
    profile.open(self, section, invitation)
  end
end

function view:back(leaveGuest)
  if self.hostRoot == self.page and self.leaveHost then self:cancelPointer(); self.leaveHost(); return end
  if self.page == "profile" then
    profile.close()
  end
  if (self.page == "shop" or self.page == "rewards") and shop.back(self) then
    self:invalidateControls()
    return
  end
  -- A leaveGuest back skips the guest: its own command already closed it,
  -- and a second back would reopen its first page.
  if not leaveGuest and self.page == "island" and island.back(self) then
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
  if self.mini then
    if self.page == "levels" then
      self.page, self.history = "play", {}
      self:invalidateControls()
      self.scroll, self.scrollMax = 0, 0
    end
    return
  end
  if self.page == "levels" then
    -- Back always leaves the selector for the title, never a finished result.
    self.page, self.history = "title", {}
    self:invalidateControls()
    self.scroll, self.scrollMax = 0, 0
    return
  end
  local previous = table.remove(self.history)
  self.page = previous or "title"
  self:invalidateControls()
  self.scroll, self.scrollMax = self.page == "shop" and self.shopPosition or 0, 0
  if self.page == "levels" then
    self.focusLevel = selector.focus(self.playedLevel,
      progress.ShoveyHighestUnlocked(self.campaign, self.progress), self.campaign.count)
  end
end

local LEAVE_SECONDS = 0.15
local tidied = 0

-- Free memory while nothing moves. A phone's browser needs several frames for it,
-- which would otherwise fall into a move.
local function tidy(growth)
  if not view.web or collectgarbage("count") < tidied * 1.25 + (growth or 0) then return end
  -- From here on this function alone frees memory.
  collectgarbage("stop")
  collectgarbage()
  tidied = collectgarbage("count")
end

-- A win is stored over several frames. Another board must not take its place before.
local function finishSaving()
  if (view.saveDue or view.proofDue) and not view.secretParent then play.save(view) end
end

function view:play(number, fromLevels)
  if not progress.ShoveyLevelUnlocked(self.campaign, self.progress, number) then
    return
  end
  -- A browser covers the old page first. Opening a board fills several frames
  -- there, which nobody sees behind the full cover.
  local cover = self.leaving
  if self.web and not self.mini and not cover then
    if number ~= self.game.level or self.game.won or self.page == "title" or self.page == "levels" then
      self.leaving = { at = self.now, color = self.page == "title" and 0x18112b or theme.background,
        page = self.page, number = number, fromLevels = fromLevels }
      return
    end
  end
  self.leaving = nil
  local firstCheckpoint = not self.playedLevel
  self.playedLevel = number
  if number ~= self.game.level or self.game.won then
    self:invalidateControls()
    finishSaving()
    self.game = assert(play.nextGame(self, number))
    self.gameAhead = nil
    self:startCompletionPath(true)
    self.finale, self.finaleDismissed = nil, nil
    self.secretParent, self.edge, self.secretWonAt = nil, nil, nil
    self.wonAt, self.enteredAt = nil, self.now
    self.slide, self.layers, self.reward, self.effects = nil, nil, nil, nil
    self.tickAt = self.now + 1
    firstCheckpoint = true
  end
  self.cover, self.staging = cover and cover.color, cover and not self.layers and "loaded" or nil
  if cover then self.enteredAt, self.enterStarts = self.now, 2 end
  if firstCheckpoint then
    -- A browser shows the board first and saves it as it does after a step.
    if self.web and not self.mini then self.stepRest, self.saveDue, self.proofDue, self.checkpointPending = {}, true, nil, true
    else play.save(self) end
  end
  if self.mini then
    self.page, self.history = "play", {}
    self:invalidateControls()
  elseif fromLevels or self.page == "title" then
    self:open("play")
  elseif self.page ~= "play" then
    self:back()
  end
  self:acknowledgeLevel()
end

function view:saveCheckpoint()
  -- A successful flush only covers writes the host accepted. Retry the board
  -- and its route together, never an intermediate slide or a secret room.
  if self.checkpointPending and not self.slide and not self.secretParent then
    play.save(self)
  end
  return love.filesystem.flush() and not self.checkpointPending
end

-- FRESH tells that the board was just loaded, so it needs no check.
function view:startCompletionPath(fresh)
  -- The last step still belongs to the route before this one.
  play.finishStep(self)
  if self.completionPath and not engine.ShoveySecret(self.game.level) then
    self.completionPath:start(self.game, levels.ShoveyLevelData(self.campaign, self.game.level), account.owner(), fresh)
  end
end

function view:acknowledgeLevel()
  local path = self.completionPath
  if self.levelReplay and path and path.level == self.game.level then
    self.replayAckFailed = not self.levelReplay:opened(self.game.level, path.map, path.owner,
      levels.ShoveyLevelData(self.campaign, self.game.level))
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
  if self.pendingCompletionCoin then play.retryRewards(self) end
  if self.game.won and self.game.level == self.campaign.count and not self.finaleDismissed then
    self:open("play")
    return
  end
  progress.ShoveyRecordWin(self.campaign, self.progress, self.game)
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
      play.retryRewards(self)
    end
    self:play(self.game.level + 1)
  elseif self.page ~= "play" then
    self:open("play")
  end
end

function view:restart()
  self:invalidateControls()
  if self.guide then pip.complete(self, { [27] = true }) end
  finishSaving()
  local nextGame = {}
  assert(engine.ShoveyLoad(self.campaign, nextGame, self.game.level))
  self.game = nextGame
  self:startCompletionPath()
  self.finale, self.finaleDismissed = nil, nil
  self.wonAt, self.enteredAt = nil, nil
  if self.guide then self.guide.level = nil end
  self.slide, self.layers, self.reward, self.effects = nil, nil, nil, nil
  self.tickAt = self.now + 1
  play.save(self)
  self:acknowledgeLevel()
end

function view:leaveFinale()
  self.page, self.history = "title", {}
  self:invalidateControls()
  self.scroll, self.scrollMax = 0, 0
  self.endedAt = self.now
end

function view:score()
  local result = levelResults.classicScore(self)
  return result.score, result.stars
end

local LOADING_FADE = 0.2
local loadingTime, splashShown, completed = 0, false, 0

local function loadCampaign()
  local browser = love.system.getOS() == "Web"
  view.flushCheckpoint = browser and love.filesystem.flush or nil
  if love.mouse.isCursorSupported() then
    view.handCursor, view.handActive = love.mouse.getSystemCursor("hand"), false
  end
  local campaignData = assert(love.filesystem.read("levels/approved.boards"))
  view.campaign = levels.ReadCampaign(campaignData, love.filesystem.read("levels/secret.json"))
  if os.getenv("SHOVEY_VERIFY_ROUTES") == "1" then
    require("./puzzle/level_replay").verifyCampaign(view.campaign)
    love.event.quit()
    return
  end
end

local function loadSettings()
  view.saveFailed = not (view.platform and view.platform.migrate or migration.run)()
  view.campaignUpdates = campaignUpdates.new(view.campaign, love.filesystem.read, love.filesystem.write,
    account.publications, love.filesystem.flush)
  view.campaign = view.campaignUpdates.campaign
  locales.load()
  settings.load(view)
  if love.system.getOS() == "Android" then
    view.chestReminder = chestReminder.new(assert(view.platform and view.platform.alarms, "Android alarm service is required"))
  end
end

local function loadProgress()
  view.progress, view.game, view.playedLevel = progress.load(view.campaign, love.filesystem.read)
  view.progressSession = shared.new("shovey.classic", localRecords.host())
  view.levelResultsHost = localRecords.host()
  view.achievements = achievements.new(localRecords.host())
  view.coinRecords = coinRecords.new(localRecords.host())
  shared.openLocal(view.progressSession, account.owner())
  shared.restore(view.progress, view.progressSession.record, view.campaign.count)
  view.pendingWins = {}
  local pathHost = {
    read = storage.read, write = love.filesystem.write, flush = love.filesystem.flush,
    checkpoint = function(game) return engine.ShoveySave(view.campaign, game) end,
    submit = account.completions,
    guestTransferable = joinedAccount.guestTransferable,
    defer = function(owner, request) return pendingWins.add(view.pendingWins, owner, request) end,
    evidenceOwner = function(owner)
      return account.temporary() and owner == account.owner() and "" or owner
    end,
  }
  view.completionPath, view.levelReplay = completionPath.new(pathHost), levelReplay.new(pathHost)
  if not view.completionPath:restore(view.game) then view:startCompletionPath() end
end

local function loadPlayer()
  local browser = love.system.getOS() == "Web"
  collectibles.read()
  collectibles.pump(view)
  view.offerControls = browser and not view.mini
  if view.mini then view.pad = false end
  view.rewards = rewards.load()
  shared.openLocal(view.rewards.shared, account.owner(), true)
  if view.allowTemporary and account.temporary() then
    -- Adopt an existing device guest before the first tap, even offline.
    local owner = account.owner()
    shared.openLocal(view.achievements.session, owner)
    coinRecords.pump(view.coinRecords, view.now, false, true)
    joinedAccount.pump(view)
    shared.restore(view.progress, view.progressSession.record, view.campaign.count)
  end
  rewards.restoreLocal(view.rewards)
  shop.refresh(view, true)
  local fill = theme.background
  love.graphics.setBackgroundColor(math.floor(fill / 65536) / 255, math.floor(fill / 256) % 256 / 255, fill % 256 / 255)
end

local function finishLoading()
  view.loaded = true
  tidy()
  if view.mini then
    view:play(view:latestLevel())
  elseif browser then
    local invitation = love.system.getURLParameter("ref") or love.system.getURLParameter("referral")
    if invitation or love.system.getURLParameter("view") == "referrals" then
      view:open("profile", "referrals", invitation)
    end
  end
  if view.mini then view.boardShade = 0 end
  if view.page == "title" then view.titleShade, view.titleAt = 0, view.now end
end

-- Yield to the host between expensive steps so it can paint and handle events.
-- The title artwork is cached here before its first interactive frame.
local startup = {
  loadCampaign, loadSettings, loadProgress,
  function() view.sheet = atlas.load() end,
  function() if not view.muted then play.loadSounds(view) end end,
  function() theme.image("assets/player/shovey-logo.png") end,
  function()
    local width, height = love.graphics.getDimensions()
    theme.image(title.background(width, height))
  end,
  loadPlayer,
  function()
    if not view.web or view.mini then return end
    view.width, view.height = love.graphics.getDimensions()
    return not play.prepareOpening(view) and "more"
  end,
  finishLoading,
}

function view.load()
  account.install(assert(view.entityProvider, "Entity provider is required"))
  -- Entity keeps the same key on signup and queues a join on sign-in.
  local platform = love.system.getOS()
  view.web = platform == "Web"
  view.mini = view.web and love.system.getURLParameter("mini") ~= nil
  -- On mobile browsers the first canvas tap otherwise opens the soft keyboard.
  if view.web then love.keyboard.setTextInput(false) end
  view.allowTemporary = view.web or (platform == "Android" and view.edition ~= "fdroid")
  loadingTime, splashShown, completed = 0, false, 0
end

function view:earnedWin(owner, win)
  local session = self.progressSession
  if not session or owner ~= session.owner then
    if session then session.poll_at = 0 end
    return false
  end
  session.now = self.now
  -- The winning move waits only for its local record. The next background
  -- poll confirms the owner and merges before publishing the pending win.
  return shared.save(session, self.game.level, self.game.won, true, win)
end

local function earnedProgress(playing)
  local session = view.progressSession
  if not session or view.page == "island" then return end
  local game = view.game
  local previous = session.owner
  local change = shared.pump(session, view.now, playing)
  if change == 2 then
    -- The first temporary key adopts this guest's records. Keep the live
    -- checkpoint and result visible while joinedAccount finishes the merge.
    if joinedAccount.continuesGuest(previous) then
      shared.pump(session, view.now, false)
      if session.bound and session.owner == account.owner() then
        if coinRecords.reserveGuest(session.owner) then shared.join(session, previous) end
        if view.completionPath.owner == previous then view.completionPath.owner = session.owner end
      end
      return
    end
    view.progress = progress.ShoveyProgressNew()
    view.game = {}
    assert(engine.ShoveyLoad(view.campaign, view.game, 1))
    view.playedLevel, view.finale, view.finaleDismissed, view.guide = nil, nil, nil, nil
    view.checkpointPending, view.stepRetryAt, view.saveDue, view.proofDue = nil, nil, nil, nil
    view.layers, view.effects, view.slide, view.reward = nil, nil, nil, nil
    view.appliedProgress, view.progressOwnerChanged = nil, true
    view:invalidateControls()
    return
  end
  if session.bound then
    -- Saves and merges replace the record. Skip unchanged frames.
    if view.appliedProgress ~= session.record then
      shared.restore(view.progress, session.record, view.campaign.count)
      view.appliedProgress = session.record
      -- Applying synced progress must not navigate away from the editor or
      -- another open screen. Play selects the latest level when entered.
      if view.page == "play" and not playing and not view.playedLevel and game.moves == 0 and not game.won then
        local latest = progress.ShoveyHighestUnlocked(view.campaign, view.progress)
        if latest ~= game.level then view:play(latest) end
      end
      if view.guide then view.guide.level = nil end
    end
  end
end

local function playingBoard()
  if view.page ~= "play" then return false end
  local game = view.game
  if not game.won or view.slide or secret.key(game.level) then return true end
  -- The result, the voyage home and the credits all move.
  if game.level == view.campaign.count then return true end
  return not levelChange.continues(levelChange.elapsed(view.now, view.wonAt))
end

local function syncScores(playing)
  if not playing and view.scoresChecked ~= account.owner() then levelResults.retry(view, account.owner()) end
  bestMoves.pump(view, playing)
end

local function syncAwards(playing, outOfTime)
  if not playing then collectibles.pump(view) end
  achievements.pump(view, playing, outOfTime)
end

local function syncCoins(playing, outOfTime)
  if coinRecords.pump(view.coinRecords, view.now, playing, false, outOfTime) then
    shop.refresh(view)
    view.walletOwner = account.owner()
  end
end

local function syncJoins()
  joinedAccount.pump(view)
end

local function syncWins(playing)
  local path = view.completionPath
  if not playing and view.pendingWins then
    if path and view.game.won and not view.slide and not view.secretParent then
      if view.checkpointPending then
        local saving = view.saveDue or view.proofDue
        if not saving and path.owner == account.owner() and (not path.retryAt or view.now >= path.retryAt) then
          path.retryAt = view.now + 1
          play.save(view)
        end
      elseif path:retry(view.game, account.owner(), view.now) == false then view.saveFailed = true end
    end
    pendingWins.pump(view.pendingWins, account.temporary() and "" or account.owner(), view.now, account.completions)
  end
end

local function syncWallet(playing)
  if view.page ~= "profile" and view.page ~= "island" and (not view.finale or view.finale.endAt) then
    rewards.offer(view.rewards, "campaign")
  end
  if not playing then
    local walletUpdated = wallet.pump(view.now)
    if walletUpdated or view.walletOwner ~= account.owner() then
      shop.refresh(view)
      view.walletOwner = account.owner()
    end
  end
end

-- The title reads the balance itself, except where that would delay its picture.
local function syncDew(playing)
  if view.web and not playing and view.page == "title" and view.dew and view.now >= view.dewAt then title.readDew(view) end
end

-- Give the result screen a chance to draw and handle Next between slow
-- provider calls. Always finish a job before yielding, even on a slow phone.
local services = { syncScores, syncAwards, syncCoins, syncJoins, syncWins, syncWallet, syncDew }
local deadline
local function outOfTime() return love.timer.getTime() >= deadline end

-- A browser draws the menus and results in the same thread. There the services
-- take turns: three in a frame, or fewer once its time is used up.
local turns = { earnedProgress, function() rewards.pump(view.rewards, view.now) end }
for _, service in ipairs(services) do turns[#turns + 1] = service end

local function syncInTurn()
  shared.outOfTime = outOfTime
  -- The account can fill a frame by itself, but not every time: it can be
  -- waiting for the services.
  if outOfTime() and not view.servicesWaited then
    view.servicesWaited = true
    return
  end
  view.servicesWaited = nil
  local first = view.nextTurn or 1
  for i = first, #turns do
    turns[i](false, outOfTime)
    -- Most have nothing to do, but even asking them all takes a while.
    if i == first + 2 or view.progressOwnerChanged or outOfTime() then
      view.nextTurn = i % #turns + 1
      return
    end
  end
  view.nextTurn = nil
end

local function syncRecords(playing, result, changed)
  local share = result or (view.web and not playing)
  if not share or changed then view.nextService = nil end
  if result and changed then
    -- Finish the local wallet transfer with the identity change, before the
    -- player can start earning under the new key.
    syncCoins(false, outOfTime)
    return
  end
  for i = view.nextService or 1, #services do
    services[i](playing, share and outOfTime or nil)
    if share and outOfTime() and i < #services then
      view.nextService = i + 1
      return
    end
  end
  view.nextService = nil
end

function love.update(dt)
  if not view.loaded then
    -- The host calls update before draw, even with local storage ready.
    loadingTime = loadingTime + math.min(dt, 1 / 30)
    -- The page has shown the picture already. Elsewhere it fades in first,
    -- because the steps below would stop the fade.
    if not splashShown or (not view.web and loadingTime < LOADING_FADE) then return end
    if completed == 0 then
      local ready = love.filesystem.isReady()
      if not ready then
        -- Keep provider callbacks moving without rereading status every frame.
        account.pump(view.waitingForStorage)
        view.waitingForStorage = true
        return
      end
      view.waitingForStorage = nil
      account.pump(false, true)
    end
    local start = love.timer.getTime()
    repeat
      if startup[completed + 1]() ~= "more" then completed = completed + 1 end
    until view.loaded or love.timer.getTime() - start >= 0.006
    return
  end
  if view.incomingReferral then
    local invitation = view.incomingReferral
    view.incomingReferral = nil
    if not view.mini then
      if view.page == "profile" then
        view:invalidateControls()
        profile.close()
        profile.open(view, "referrals", invitation)
      else
        view:open("profile", "referrals", invitation)
      end
    end
  end
  view.now = view.now + dt
  -- A level played for minutes, or a page left open, cannot wait for the next one.
  tidy(64 * 1024)
  local leaving = view.leaving
  if leaving and leaving.page ~= view.page then leaving, view.leaving = nil, nil end
  if leaving then
    -- Open the board once a picture of the full cover is on the screen.
    if leaving.tidied then view:play(leaving.number, leaving.fromLevels)
    elseif leaving.covered then
      tidy()
      leaving.tidied = true
    end
    return
  end
  -- One part per frame: the picture of a step, then what follows it, then its save.
  local rest = view.stepRest
  if rest and not rest.shown then rest.shown = true
  elseif rest and not rest.heard then play.soundStep(view, 0.004)
  elseif rest then play.finishStep(view)
  elseif view.saveDue or view.proofDue or view.stepRetryAt then play.saveStep(view, view.web)
  elseif view.page == "play" and not view.staging and not (view.layers and view.layers.blocks) then play.prepareStep(view) end
  if view.page == "levels" and view.levelVelocity then selector.coast(view, dt) end
  if view.checkpointFlushAt and view.now >= view.checkpointFlushAt then
    view.checkpointFlushFailed = not view.flushCheckpoint()
    view.checkpointFlushAt = view.checkpointFlushFailed and view.now + 1 or nil
  end
  -- Keep service callbacks, account merges and reminder I/O outside the
  -- playable board, including the wait for the first move and the win fade.
  local playing = playingBoard()
  local result = not playing and view.page == "play" and view.game.won and view.game.level < view.campaign.count
    and not view.checkpointPending and not view.saveFailed and not rewardCard.active(view)
  local opening = result and view.resultGame ~= view.game
  -- In a browser the account and its records wait until the stars have landed.
  local landing = result and view.web and not opening and view.now - view.resultAt < resultView.DONE
  if (playing or opening or landing) and not rewardCard.active(view) then
    view.nextService = nil
    if view.pendingHints or view.pendingCompletionCoin or view.pendingCollectible then play.retryRewards(view, view.now) end
    play.update(view)
    if view.web then play.prepareNext(view) end
    return
  end
  deadline = love.timer.getTime() + (result and 0.006 or 0.003)
  local changed = account.background(view, playing)
  if changed then
    -- Do not let the old one-second poll deadline span an owner change.
    view.progressSession.poll_at = 0
    view.achievements.session.poll_at = 0
    view.rewards.shared.poll_at, view.rewards.refreshAt = 0, 0
    view.coinRecords.at = 0
  end
  if view.chestReminder and chestReminder.active(view.chestReminder, love.window.hasFocus(), view.page) then
    chestReminder.pump(view.chestReminder, os.time())
  end
  if island then island.pump(view) end
  if view.pendingHints or view.pendingCompletionCoin or view.pendingCollectible then play.retryRewards(view, view.now) end
  local shared = view.web and not playing and not changed
  if not shared then
    view.nextTurn = nil
    earnedProgress(playing)
  end
  local path = view.completionPath
  -- Bind an untouched board as soon as its owner is known. Progress can
  -- still be loading when the player starts moving after a browser reload.
  if path and account.owner() ~= nil and (view.progressOwnerChanged or
    (path.owner == nil and view.game.moves == 0 and not view.game.won and not view.game.lost)) then
    view:startCompletionPath()
    view.levelReplay:reset(account.owner())
    view.progressOwnerChanged = nil
  end
  if view.levelReplay and view.page == "levels" and not selector.scrolling(view) then view.levelReplay:pump(12) end
  if shared then syncInTurn() else
    rewards.pump(view.rewards, view.now)
    syncRecords(playing, result, changed)
  end
  if view.campaignUpdates and (view.page == "title" or view.page == "levels") then
    local updated = campaignUpdates.pump(view.campaignUpdates, view.now)
    if updated then
      view.campaign, view.previews = updated, {}
      if view.scoresDeferred then view.scoresChecked = nil end
      if view.levelReplay then view.levelReplay:reset(account.owner()) end
      if view.game.moves == 0 and not view.game.won and not view.game.lost and not view.secretParent then
        engine.ShoveyLoad(updated, view.game, view.game.level)
        view:startCompletionPath()
        view.layers, view.effects = nil, nil
        if view.guide then view.guide.level = nil end
      end
    end
  end
  if view.editor and (view.page ~= "play" or not playing) then editor.accountUpdate(view) end
  if rewardCard.active(view) then return end
  if view.web and view.page == "play" and not outOfTime() then play.prepareNext(view) end
  if view.page == "play" then
    play.update(view)
  elseif view.page == "hints" then
    hintView.update(view)
  elseif view.page == "editor_hints" then
    hintView.update(view.editor.test)
  elseif view.page == "editor_edit" then
    editor.check(view)
  elseif view.page == "editor_test" then
    editor.update(view)
  elseif view.page == "island" then
    island.update(view)
  end
end

function love.draw()
  if not view.loaded then
    local width, height = love.graphics.getDimensions()
    local progress = completed / #startup
    if view.web then title.loading(width, height, 0.7 + 0.3 * progress, 1)
    else title.loading(width, height, progress, math.min(1, loadingTime / LOADING_FADE)) end
    splashShown = true
    return
  end
  view.width, view.height = love.graphics.getDimensions()
  -- Behind the full cover only memory is freed, which needs the whole frame.
  local leaving = view.leaving
  if leaving and leaving.covered then
    theme.box(0, 0, view.width, view.height, leaving.color)
    return
  end
  view.landscape = orientation.BoardLandscape(view.width, view.height)
  view.targets, view.scrollArea, view.padHover = {}, nil, false
  pages[view.page].draw(view)
  -- The title appears out of the page on which the credits ended.
  if view.endedAt then
    local shade = 1 - (view.now - view.endedAt) / 0.4
    if shade > 0 and view.page == "title" then
      theme.box(0, 0, view.width, view.height, theme.background, nil, nil, math.min(1, shade))
    else view.endedAt = nil end
  end
  -- The first picture of an embedded board takes longest, so it counts as a short one.
  local appearing = view.boardShade
  if appearing then
    if appearing < 1 then title.reveal(view, appearing) else view.loadingPicture:release() view.loadingPicture = nil end
    view.boardShade = appearing < 1 and math.min(1, appearing + math.min(love.timer.getDelta(), 1 / 30) / 0.25) or nil
  end
  if leaving then
    local shade = math.min(1, (view.now - leaving.at) / LEAVE_SECONDS)
    theme.box(0, 0, view.width, view.height, leaving.color, nil, nil, shade)
    view.targets, view.scrollArea, view.padHover = {}, nil, false
    leaving.covered = shade == 1
    return
  end
  if levelUpdatesQuestion.active(view) then
    levelUpdatesQuestion.draw(view)
  elseif view.page == "play" and view.offerControls and not view.controlsChosen then
    settings.choose(view)
  end
  rewardCard.draw(view)
  theme.buttonFeedback(view)
end

function love.urlopened(url)
  local code = url:match("^https://dew%.waozi%.xyz/invite/([^?#]+)")
  if code and #code == 32 and code:match("^[0-9a-fA-F]+$") then
    view.incomingReferral = code:lower()
  end
end

function love.keypressed(key)
  if not view.loaded or view.leaving or (view.page == "play" and view.staging) then return end
  if levelUpdatesQuestion.active(view) then return end
  if view.page == "play" and view.offerControls and not view.controlsChosen then return end
  if rewardCard.active(view) then
    if key == "escape" then rewards.close(view.rewards)
    elseif key == "return" or key == "space" then rewardCard.claim(view) end
    return
  end
  if view.page == "profile" then
    profile.key(view, key)
    return
  end
  if view.editor and editor.key(view, key) then
    return
  end
  if view.page == "island" then
    if island.key(view, key) then
      return
    end
    -- The guest answered "leave"; go to the parent page without sending
    -- another back into the guest.
    view:back(true)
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
  elseif view.page == "collectibles" then
    book.key(view, key)
  elseif view.page == "rewards" then
    if key == "return" or key == "space" then shop.claim(view) end
  elseif view.page == "title" then
    if key == "return" or key == "space" then
      title.activate(view)
    end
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
  if not view.loaded then return end
  if not focused then
    play.saveStep(view)
    view:cancelPointer()
    view.mouseX, view.mouseY = nil, nil
  end
end

function love.mousefocus(inside)
  if not view.loaded then return end
  if inside then
    view.mouseX, view.mouseY = love.mouse.getPosition()
  else
    view.mouseX, view.mouseY = nil, nil
  end
end

function love.resize()
  if not view.loaded then return end
  view:invalidateControls()
end

function love.mousepressed(x, y, button, istouch)
  if not view.loaded then return end
  view.mouseX, view.mouseY = x, y
  if view.page == "profile" and not view.pointer and not theme.targetAt(view, x, y) then
    if ui.mousepressed(x, y, button, istouch) then
      view.pointer = { x = x, y = y, ui = true }
    end
    return
  end
  if button ~= 1 or view.pointer then return end
  local target = theme.targetAt(view, x, y)
  view.pointer = { x = x, y = y, target = target, at = love.timer.getTime() }
  if view.page == "levels" then
    if view.levelVelocity and theme.inside(view.scrollArea, x, y) then view.pointer.target = nil end
    view.levelVelocity = nil
    if istouch then view.pointer.sampleAt = love.timer.getTime() end
  end
  if target then
    if target.press then target.press(x, y) end
    return
  end
  if levelUpdatesQuestion.active(view) then view.pointer = nil; return end
  if view.page == "play" and view.offerControls and not view.controlsChosen then return end
  if view.page == "play" and view.grid then
    play.press(view, x, y)
  elseif view.page == "editor_edit" or view.page == "editor_test" or view.page == "editor_export" then
    editor.press(view, x, y)
  elseif view.page == "island" then
    island.press(view, x, y)
  end
end

function love.mousereleased(x, y, button, istouch, presses)
  if not view.loaded then return end
  view.mouseX, view.mouseY = x, y
  local pointer = view.pointer
  if pointer and pointer.ui then
    view.pointer = nil
    if ui.isOpen() then ui.mousereleased(x, y, button, istouch, presses) end
    return
  end
  if button ~= 1 or not pointer then return end
  if presses == 0 then
    view:cancelPointer()
    return
  end
  view.pointer = nil
  if pointer.scrolled then
    if view.page == "levels" and pointer.velocity and love.timer.getTime() - pointer.sampleAt < 0.09 then
      view.levelVelocity = pointer.velocity
    end
    return
  end
  if pointer.target then
    if pointer.target.drag then return end
    local target = theme.targetAt(view, x, y)
    if theme.sameTarget(pointer.target, target) then target.action(x, y) end
  elseif view.page == "play" then
    play.release(view, x, y)
  elseif view.page == "editor_edit" or view.page == "editor_test" or view.page == "editor_export" then
    editor.release(view, x, y)
  elseif view.page == "island" then
    island.release(view, x, y)
  end
end

function love.mousemoved(x, y, dx, dy, istouch)
  if not view.loaded then return end
  view.mouseX, view.mouseY = x, y
  local pointer = view.pointer
  if view.page == "profile" and not (pointer and pointer.target) then
    ui.mousemoved(x, y, dx, dy, istouch)
    return
  end
  if not pointer then return end
  if pointer.target and pointer.target.drag then pointer.target.drag(x, y); return end
  if view.page == "play" and not pointer.target then
    play.move(view, x, y)
  elseif (view.page == "editor_edit" or view.page == "editor_test" or view.page == "editor_export") and editor.move(view, x, y) then
    return
  elseif view.page == "island" and view.island.selector and pointer.y < view.height - 88 and
    (pointer.scrolled or math.abs(x - pointer.x) + math.abs(y - pointer.y) > 6) then
    pointer.scrolled = true
    island.pan(view, dx, dy)
  elseif view.page == "island" and not pointer.target and not view.island.book and island.move(view, x, y) then
    return
  elseif view.scrollMax > 0 and theme.inside(view.scrollArea, pointer.x, pointer.y) and
      (pointer.scrolled or math.abs(y - pointer.y) > 6) then
    if view.page == "levels" and pointer.sampleAt then selector.drag(pointer, dy) end
    pointer.scrolled = true
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - dy))
  end
end

function love.wheelmoved(x, y)
  if not view.loaded then return end
  if levelUpdatesQuestion.active(view) then return end
  if y == 0 and x == 0 then return end
  if view.page == "profile" then
    ui.wheelmoved(x, y)
    return
  end
  if view.page == "island" and not view.island.book then
    if view.pointer then view.pointer.scrolled = true end
    island.wheel(view, y)
  elseif view.scrollMax > 0 then
    if view.pointer then view.pointer.scrolled = true end
    view.levelVelocity, view.lastWheel = nil, view.now
    local step = view.page == "levels" and view.levelStep or 48
    view.scroll = math.max(0, math.min(view.scrollMax, view.scroll - y * step))
  end
end

function love.textinput(value)
  if not view.loaded then return end
  if view.page == "profile" then
    ui.textinput(value)
    return
  end
  if view.page == "island" then island.textinput(view, value); return end
  if view.editor then editor.textinput(view, value) end
end

function love.textedited(value)
  if view.loaded and view.editor then editor.textedited(view, value) end
end

return view
