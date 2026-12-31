local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local board = require("./shovey_board")
local effects = require("./board_effects")
local replay = require("../puzzle/level_replay")
local controls = require("./controls")
local levelChange = require("./level_change")
local account = require("../profile/account")
local progress = require("../profile/progress")
local levelResults = require("../profile/level_results")
local coins = require("../shop/completion_coins")
local theme = require("../ui/shovey_theme")
local locales = require("../i18n/locales")
local text = locales.text
local orientation = require("../ui/orientation")
local atlas = require("../ui/sprite_atlas")
local collectibles = require("../shop/collectibles")
local book = require("../shop/collectible_book")
local shop = require("../shop/shop_state")
local hints = require("../guide/hints")
local pip = require("../guide/guide_view")
local secret = require("./secret_travel")
local rewards = require("../shop/rewards")
local levels = require("../puzzle/levels")
local finale = require("./finale")
local result = require("./result_view")
local frame = require("../shop/shop_frame")
local play = {}
local SLIDE_SECONDS = 0.06
local audio = { "push", "pit", "goal", "pickup", "door", "teleport", "shot", "won", "lost" }
local art = "assets/shovey/controls/"

local function attemptOwner(view)
  if view.completionPath and view.completionPath.level == view.game.level then
    return view.completionPath.owner
  end
  return account.owner()
end

local function soundSource(view, event)
  if not view.sounds[event] then
    view.sounds[event] = love.audio.newSource("assets/shovey/sounds/" .. audio[event] .. ".wav", "static")
  end
  return view.sounds[event]
end

function play.loadSounds(view)
  for event = 1, #audio do soundSource(view, event) end
end

function play.sound(view, event)
  if event > 0 and not view.muted then
    local source = soundSource(view, event)
    if view.sound then
      view.sound:stop()
    end
    source:play()
    view.sound = source
  end
end

-- The player's progress, score and proof use the same filesystem. Only a
-- completed flush covers all three, even when the route was already queued.
local winParts = {
  function(view, work)
    if view.earnedWin and not view:earnedWin(work.path.owner, work.win) then view.saveFailed = true end
    if view.achievements then view.achievements.dirty = true end
  end,
  function(view, work)
    work.kept, work.best = work.path:keepBest(work.game, work)
    if work.route then return true end
    -- A busy proof file must not prevent the player earning the unlock.
    if not work.kept then view.saveFailed = true end
  end,
  function(view, work)
    if work.kept and view.levelResultsHost and not levelResults.rememberClassic(view, work.best, work.win) then
      view.saveFailed = true
    end
  end,
  function(view, work)
    local path = work.path
    if not work.kept or path.submitted then return end
    if not work.request then work.request = path:request(work.game); return true end
    local status
    status, work.flushed = path:submit(work.game, true, work.request)
    if status == 2 and view.progressSession then view.progressSession.poll_at = 0 end
    work.submitted = path.submitted
  end,
  function(view, work)
    if work.submitted and not work.path:save(work.game, work.checkpoint) then view.saveFailed = true end
  end,
  function(view, work)
    local win = work.win
    if win then
      local flushed = work.flushed
      if flushed == nil then flushed = work.path.host.flush() end
      if win.progress then win.progress.durable = flushed end
      if win.score then win.score(flushed) end
      if not flushed then view.saveFailed = true end
    end
    view.checkpointPending = view.saveFailed
  end,
}

local function winWork(path, game, checkpoint)
  return { path = path, game = game, checkpoint = checkpoint, win = path.host.flush and {}, part = 0 }
end

-- Does one part of WORK. Some take two frames. Answers whether that was the last one.
local function saveWinPart(view, work)
  if winParts[work.part + 1](view, work) then return false end
  work.part = work.part + 1
  return work.part == #winParts
end

-- What a step leaves for the frames after its picture: its sound, then its place in
-- the route, its lesson and the copies that the next step and the next save start from.
-- Works out the boards of a slide that are still missing, for up to SECONDS.
-- Answers whether the slide is complete.
local function finishSlide(rest, seconds)
  local slide = rest.slide
  if not slide or slide.done then return true end
  local deadline = seconds and love.timer.getTime() + seconds
  repeat rules.ShoveySlideOn(slide) until slide.done or (deadline and love.timer.getTime() >= deadline)
  rest.final = slide.last
  rest.route = rest.route or (slide.last.direction ~= rest.before.direction and slide.frames)
  return slide.done
end

function play.soundStep(view, seconds)
  local rest = view.stepRest
  if not finishSlide(rest, seconds) then return end
  if rest.changed and not rest.heard and not view.muted then
    -- A slide that changed no more cells ends on the same ones it started with.
    play.sound(view, rules.ShoveyEvent(rest.before, rest.final, rest.final.ground == rest.game.ground and rest.changes or nil))
  end
  rest.heard = true
end

function play.finishStep(view)
  local rest = view.stepRest
  if not rest then return end
  play.soundStep(view)
  view.stepRest = nil
  local before, game, changes, cache = rest.before, rest.game, rest.changes, rest.cache
  if rest.route and view.completionPath then view.completionPath:action(before, rest.route, rest.direction) end
  if rest.changed and not rest.observed then pip.observe(view, before, game, changes) end
  if view.game == game and cache and engine.ShoveySaveChanges(cache, game, changes) then
    rules.ShoveyCatchUp(before, game, changes)
    cache.previous, cache.reacting = before, changes.reacting
    view.checkpointCache, view.previousBoard = cache, before
  end
end

-- The board moved by itself. Nothing kept from the last step fits it any more.
local function boardMoved(view)
  view.checkpointCache, view.preparing = nil, nil
  if view.stepRest then view.stepRest.cache = nil end
end

-- Blocks that moved on their own show their new place one after the other, each in
-- a frame of its own, or all at once before the board changes again.
local function showBlocks(view, count)
  local blocks = view.layers and view.layers.blocks
  if not blocks then return end
  view.layers.hintTarget = nil
  for _ = 1, math.min(count or #blocks, #blocks) do
    view.layers = board.afterBlocks(view.layers, table.remove(blocks, 1), view.game, view.now, view.boardLandscape, view.walls)
    if not view.layers then return end
  end
  if #blocks == 0 then view.layers.blocks = nil end
end

-- While the board waits for a move, get ready for it in parts that each fit
-- into one frame: the copy to compare with, the save and the cells that react.
-- Answers whether nothing is left to do.
local copied = { "ground", "objects", "light_from", "tiles", "decorations" }

function play.prepareStep(view)
  local game, cache = view.game, view.checkpointCache
  if view.slide or view.edge or game.won or game.lost then return true end
  local before = view.previousBoard
  if before and cache and cache.previous == before and cache.ground == game.ground then
    if not cache.reacting then cache.reacting = rules.ShoveyReacting(game) end
    return true
  end
  local preparing = view.preparing
  if not preparing or preparing.ground ~= game.ground then
    preparing = { ground = game.ground, copy = {} }
    view.preparing = preparing
  end
  for _, layer in ipairs(copied) do
    if not preparing.copy[layer] then
      preparing.copy[layer] = rules.ShoveyCopyCells(game[layer])
      return
    end
  end
  if not cache or cache.ground ~= game.ground then
    view.checkpointCache = { tracked = true }
    engine.ShoveySave(view.campaign, game, view.checkpointCache)
    return
  end
  rules.ShoveyCatchUp(preparing.copy, game)
  cache.previous, view.previousBoard, view.preparing = preparing.copy, preparing.copy, nil
end

-- The route that proves the saved position.
local function saveProof(view, game, checkpoint)
  view.proofDue = nil
  view.checkpointPending = false
  local path = view.completionPath
  if not path or path.level ~= game.level or path:save(game, checkpoint) then return true end
  view.saveFailed, view.checkpointPending = true, true
  if not game.won then view.stepRetryAt = view.now + 1 end
end

-- PARTS leaves the route for another frame.
function play.save(view, parts)
  play.finishStep(view)
  local game = view.game
  view.saveDue, view.proofDue = nil, nil
  local coinFailed = false
  if game.won and game.level >= 1 and game.level <= view.campaign.count and game.level % 3 == 0 and
    not view.progress.completed[game.level] and progress.ShoveyLevelUnlocked(view.campaign, view.progress, game.level) then
    local owner = attemptOwner(view)
    local award
    if owner ~= nil then award = coins.award(game.level, owner) end
    if award == nil then
      coinFailed = owner == nil or not coins.defer(game.level, owner)
      -- The journal combines all levels for one owner. Keep one retry per
      -- profile and only the newest board for the reward animation.
      local head = view.pendingCompletionCoin
      if head then
        head.game = nil
        if head.owner == nil then head = head.next end
      end
      local previous, entry = nil, head
      while entry and entry.owner ~= owner do previous, entry = entry, entry.next end
      if entry then
        if previous then previous.next = entry.next else head = entry.next end
      else entry = { owner = owner } end
      entry.game, entry.retryAt, entry.next = game, view.now + 0.25, head
      view.pendingCompletionCoin = entry
    elseif award > 0 and owner == account.owner() then
      view.reward, view.coins = award, shop.balance()
      play.sound(view, 4)
    end
  end
  if secret.key(game.level) then return end
  progress.ShoveyRecordWin(view.campaign, view.progress, game)
  if game.won and view.rewards.campaign == 0 then
    local all = true
    for level = 1, view.campaign.count do
      if not view.progress.completed[level] then all = false; break end
    end
    if all and rewards.earn(view.rewards, "campaign", view.now) < 0 then view.saveFailed = true; return end
  end
  -- Persist the same position in the campaign and its completion trace.
  view.checkpointCache = view.checkpointCache or { tracked = true }
  local checkpoint = engine.ShoveySave(view.campaign, game, view.checkpointCache)
  view.campaignHeader = view.campaignHeader or {}
  local campaign = progress.ShoveyCampaignSave(view.campaign, view.progress, game, checkpoint, view.campaignHeader)
  view.saveFailed = not love.filesystem.write("local.campaign", campaign)
  view.checkpointPending = view.saveFailed
  view.stepRetryAt = view.saveFailed and not game.won and view.now + 1 or nil
  if view.flushCheckpoint and not view.saveFailed then
    view.checkpointFlushAt = view.checkpointFlushAt or view.now + 0.5
  end
  local path = view.completionPath
  if path and path.level == game.level and not view.saveFailed then
    if parts then
      view.proofDue, view.checkpointPending = { game = game, checkpoint = checkpoint }, true
      if coinFailed then view.saveFailed = true end
      return
    end
    if not saveProof(view, game, checkpoint) then return end
    if game.won then
      local work = winWork(path, game, checkpoint)
      while not saveWinPart(view, work) do end
    end
  end
  if coinFailed then view.saveFailed = true end
end

local function saveCollectible(view, pending)
  local result = collectibles.record(pending.index, pending.owner)
  if result < 0 then
    if not pending.journaled then pending.journaled = collectibles.defer(pending.index, pending.owner) end
    pending.retryAt = view.now + 0.25
    return
  end
  if pending.journaled and view.bookRecovered == pending.owner then view.bookRecovered = nil end
  if result == 1 and pending.owner == account.owner() then
    if view.achievements then view.achievements.dirty = true end
    view.collectible, view.collectibleAt = pending.index, view.now
    play.sound(view, 4)
  end
  return true
end

local function pickupHint(view, level)
  local owner = attemptOwner(view)
  if owner == nil or (view.hintPickupLevel == level and view.hintPickupOwner == owner) then return end
  view.hintPickupLevel, view.hintPickupOwner = level, owner
  local picked = shop.hintReward(level, owner)
  if picked == nil then
    view.pendingHints = view.pendingHints or {}
    view.pendingHints[owner] = view.now + 0.25
  elseif picked and owner == account.owner() then view.hintFoundAt = view.now end
end

-- Updates supply the clock. Explicit actions such as Next retry immediately.
function play.retryRewards(view, now)
  if view.pendingHints then
    for owner, at in pairs(view.pendingHints) do
      if not now or now >= at then
        local done, changed = shop.recoverHints(owner)
        if done then view.pendingHints[owner] = nil else view.pendingHints[owner] = view.now + 0.25 end
        if changed and owner == account.owner() then view.hintFoundAt = view.now end
      end
    end
    if not next(view.pendingHints) then view.pendingHints = nil end
  end
  -- A refused write for one profile must not strand another profile's
  -- in-memory marks when its retry file was also unavailable.
  local previous, coin = nil, view.pendingCompletionCoin
  while coin do
    if not now or now >= coin.retryAt then
      if coin.owner == nil and coin.game == view.game then
        coin.owner = attemptOwner(view)
        if coin.owner ~= nil then coins.defer(coin.game.level, coin.owner) end
      end
      local done, changed
      if coin.owner ~= nil then done, changed = coins.recover(coin.owner) end
      if done or (coin.owner == nil and coin.game ~= view.game) then
        if previous then previous.next = coin.next else view.pendingCompletionCoin = coin.next end
      else
        coin.retryAt, previous = view.now + 0.25, coin
      end
      if changed and coin.owner == account.owner() then
        view.coins = shop.balance()
        if coin.game and coin.game == view.game then view.reward = coins.AMOUNT; play.sound(view, 4) end
      end
    else previous = coin end
    coin = coin.next
  end
  local item = view.pendingCollectible
  previous = nil
  while item do
    if (not now or not item.retryAt or now >= item.retryAt) and saveCollectible(view, item) then
      if previous then previous.next = item.next else view.pendingCollectible = item.next end
    else previous = item end
    item = item.next
  end
end

function play.act(view, direction)
  local game = view.game
  -- Nobody can see a board that still gets ready behind the cover.
  if view.page ~= "play" or view.staging or view.slide or view.edge or game.won or game.lost then
    return
  end
  -- A plain step already proved the destination is on the board and
  -- changes no cells. Record its one trace cell without building frames.
  local walk, to, finish = rules.ShoveyPlainWalk(game, direction)
  local crossing = not walk and not finish and secret.edge(view.campaign, game, view.secretParent, direction)
  if crossing then
    local discovery = secret.key(crossing.level)
    if discovery then
      view.secretParent = game
      if not love.filesystem.write(discovery, "1") then view.saveFailed = true end
    else
      view.secretParent = nil
    end
    view.edge = { previous = game, crossedAt = view.now, direction = direction }
    view.game, view.layers, view.effects = crossing, nil, nil
    view.tickAt = view.now + 1
    return
  end
  play.finishStep(view)
  showBlocks(view)
  -- This action extends the route, so the position before it needs no proof.
  if view.proofDue then view.proofDue, view.saveDue = nil, true end
  if not view.mini then pip.prepare(view) end
  if walk or finish then
    game.direction, game.player, game.moves = direction, to, game.moves + 1
    if view.completionPath then view.completionPath:walk(game) end
    if view.layers then view.layers.hintTarget = nil end
    if view.effects then view.effects.portal = nil end
    view.stepRest, view.saveDue = {}, true
    if not view.secretParent then view.checkpointPending = true end
    if finish then
      game.won = true
      -- On a win the guide reads only the unchanged board layers.
      pip.observe(view, game, game)
      if not view.muted then play.sound(view, rules.SHOVEY_EVENT_WON) end
      if not view.web then play.save(view) end
    elseif not view.mini and view.guide and view.guide.waiting then pip.prepare(view) end
    return
  end
  -- The copy from the last move is still right unless the board changed by
  -- itself, which discards the save cache as well.
  local cache, before = view.checkpointCache, view.previousBoard
  view.checkpointCache, view.previousBoard, view.preparing = nil, nil, nil
  if before and cache and cache.previous == before and cache.ground == game.ground then
    rules.ShoveyCatchUp(before, game)
  else before = rules.ShoveyCopy(game) end
  local push = rules.ShoveyPushCells(game, direction, cache and cache.previous == before and cache.reacting)
  local sliding = {}
  local frames, changed = replay.frames(game, direction, true, sliding)
  local changes = rules.ShoveyChanges(before, frames[1], push)
  view.game = frames[1]
  if view.layers then
    view.layers.hintTarget = nil
    view.layers = board.afterMove(view.layers, before, view.game, view.now, view.boardLandscape, view.walls, changes)
  end
  if #frames > 1 then
    view.slide = { frames = frames, index = 2, at = view.now + SLIDE_SECONDS }
  end
  view.stepRest = { before = before, game = view.game, final = frames[#frames], changes = changes,
    cache = view.game == game and cache, changed = changed, slide = sliding.frames and sliding,
    route = (changed or frames[#frames].direction ~= before.direction) and frames, direction = direction }
  if changed then
    view.effects = effects.record(view.effects, before, view.game, view.now, changes)
    if view.game.won or view.game.lost then play.finishStep(view) end
    -- The picture of a step has enough to do. Save it with the next one.
    if not view.slide then
      view.saveDue = true
      if not view.secretParent then view.checkpointPending = true end
      if view.game.won and not view.web then play.save(view) end
    end
  end
end

function play.saveStep(view, parts)
  -- A new action saves immediately. A refused ordinary checkpoint retries
  -- while idle, without entering the separate win or secret-room paths.
  if view.slide then return end
  play.finishStep(view)
  local saving = view.proofDue and not view.saveDue
  while saving do
    local proof = view.proofDue
    if proof.win then
      proof.work = proof.work or winWork(view.completionPath, proof.game, proof.checkpoint)
      if saveWinPart(view, proof.work) then view.proofDue = nil end
    elseif saveProof(view, proof.game, proof.checkpoint) and proof.game.won then
      proof.win, view.proofDue, view.checkpointPending = true, proof, true
    end
    -- Leaving the app cannot wait for later frames.
    if parts or not view.proofDue then return end
  end
  if view.saveDue or (view.stepRetryAt and view.checkpointPending and view.now >= view.stepRetryAt and
      not view.secretParent and not view.game.won) then play.save(view, parts) end
end

function play.updateSecretWin(view)
  if view.game.won and view.secretParent and not view.slide then
    view.secretWonAt = view.secretWonAt or view.now
    if levelChange.continues(levelChange.elapsed(view.now, view.secretWonAt)) then
      view.game, view.secretParent, view.secretWonAt = view.secretParent, nil, nil
      view.layers, view.effects, view.edge = nil, nil, nil
      view.enteredAt = view.now
    end
  end
end

function play.updateLevelChange(view)
  play.updateSecretWin(view)
  if view.enterStarts then
    -- The first pictures are a full cover and take a browser longer. Count from their end.
    view.enteredAt = view.now
    if view.enterStarts <= 0 then view.enterStarts = nil end
  end
  if view.enteredAt and levelChange.elapsed(view.now, view.enteredAt) >= levelChange.FADE_IN then
    view.enteredAt, view.cover = nil, nil
  end
  if view.secretParent or not view.game.won or view.game.level >= view.campaign.count or view.slide then return end
  view.wonAt = view.wonAt or view.now
end

function play.resultVisible(view, animating)
  if not view.game.won then
    view.finaleDismissed = nil
    return false
  end
  -- The last level has no celebration on the board that hides its save and the painting of its card.
  if view.web and view.game.level == view.campaign.count and (view.saveDue or view.proofDue or view.painting) then return false end
  return not view.finaleDismissed and not view.slide and not view.secretParent and not secret.key(view.game.level) and
    not animating and (view.game.level == view.campaign.count or levelChange.continues(levelChange.elapsed(view.now, view.wonAt)))
end

local function findHintFloor(view)
  local level = view.game.level
  if view.hintFloorLevel == level then return end
  local ahead = view.hintFloorAhead
  if not ahead or ahead.level ~= level or ahead.campaign ~= view.campaign then
    ahead = { floor = hints.floor(view.campaign, level) }
  end
  view.hintFloorLevel, view.hintFloor, view.hintFloorAhead = level, ahead.floor, nil
end

-- Finds the hint of a level that opens next. Answers whether it was known.
local function aheadHintFloor(view, level)
  local ahead = view.hintFloorAhead
  if ahead and ahead.level == level and ahead.campaign == view.campaign then return true end
  view.hintFloorAhead = { level = level, campaign = view.campaign, floor = hints.floor(view.campaign, level) }
  return false
end

function play.update(view)
  if view.staging then return end
  if not view.mini then pip.prepare(view) end
  -- The card of a win is painted while the board still shows, after the win is saved.
  view.painting = nil
  local last = view.game.level == view.campaign.count and not view.finaleDismissed
  if view.grid and view.game.won and (view.wonAt or last) and not (view.saveDue or view.proofDue or view.stepRest or view.slide) then
    view.painting = not result.prepare(view)
    -- The voyage home follows the result. Its pictures wait until the card is at rest.
    if last and not view.painting and view.resultGame == view.game and view.now - view.resultAt >= result.DONE then
      finale.prepare(view, 0.008)
    end
  end
  if view.edge and view.now - view.edge.crossedAt >= 0.55 then view.edge = nil end
  if view.game.level == levels.CHEST_LEVEL and view.game.player == secret.CHEST_CELL and
    view.game.tiles[secret.CHEST_CELL] == 78 and view.game.ground[secret.CHEST_CELL] == 0 and view.rewards.chest == 0 then
    local earned = rewards.earn(view.rewards, "chest", view.now)
    if earned < 0 then view.saveFailed = true end
    if earned > 0 then
      rewards.open(view.rewards, "chest", view.now)
      pickupHint(view, levels.CHEST_LEVEL)
      play.sound(view, 3)
    end
  end
  local slide = view.slide
  if slide and view.now >= slide.at then
    -- A long slide still works out its last boards while the first ones show.
    local rest = view.stepRest
    if rest and rest.slide and not rest.slide.done and slide.frames[slide.index + 1] then
      if rest.changed and not rest.observed then pip.observe(view, rest.before, rest.game, rest.changes) end
      rest.observed = true
    else play.finishStep(view) end
    local nextFrame = slide.frames[slide.index]
    local before = view.game
    view.game = nextFrame
    -- Unchanged cells need no search: only those that react to others can matter.
    local cache = view.checkpointCache
    local reacting = nextFrame.ground == before.ground and cache and cache.ground == before.ground and cache.reacting
    local changes = reacting and { remote = reacting, reacting = reacting } or rules.ShoveyChanges(before, nextFrame)
    view.effects = effects.record(view.effects, before, nextFrame, view.now, changes)
    pip.observe(view, before, nextFrame, changes)
    if view.layers then
      view.layers.hintTarget = nil
      view.layers = board.afterMove(view.layers, before, nextFrame, view.now, view.boardLandscape, view.walls, changes)
    end
    slide.index = slide.index + 1
    slide.at = view.now + SLIDE_SECONDS
    if slide.index > #slide.frames then
      view.slide = nil
      if view.web and view.game.won and not view.secretParent then view.saveDue, view.checkpointPending = true, true
      else play.save(view) end
    end
  end
  if view.game.level == view.campaign.count and (not view.game.won or view.finaleDismissed) and not pip.active(view) then
    finale.update(view, play.act)
  end
  if not view.slide and not view.edge then
    if view.now < view.tickAt then showBlocks(view, 1) else
      local moved, changed = rules.ShoveyBlocksTick(view.game)
      if moved then
        showBlocks(view)
        if view.layers then view.layers.blocks = changed end
        boardMoved(view)
      end
      view.tickAt = view.now + 1
    end
    if not view.game.noAnimals then
      local moved, steps
      local cache = view.checkpointCache
      local reacting = cache and cache.ground == view.game.ground and cache.reacting or nil
      view.effects, moved, steps = effects.wander(view.effects, view.game, view.now)
      if moved then boardMoved(view) end
      if moved and view.layers then
        view.layers.hintTarget = nil
        board.afterAnimals(view.layers, steps, view.game, view.now, view.boardLandscape, view.walls, reacting)
      end
    end
  end
  if not view.game.lost then
    local owner = collectibles.onLevel[view.game.level] and attemptOwner(view)
    local index = owner and collectibles.available(view.game.level, owner, view.pendingCollectible, view.game.player)
    if index then
      local item = { index = index, owner = owner, next = view.pendingCollectible }
      if not saveCollectible(view, item) then view.pendingCollectible = item end
    end
    findHintFloor(view)
    if view.hintFloor == view.game.player then pickupHint(view, view.game.level)
    elseif view.hintPickupLevel then view.hintPickupLevel, view.hintPickupOwner = nil, nil end
  end
  local gesture = view.gesture
  if gesture and (pip.active(view) or view.edge or view.game.won or view.game.lost or rewards.card(view.rewards)) then
    view.gesture = nil
  elseif gesture and not gesture.outside and (not view.pad or gesture.direction) then
    local direction = controls.hold(gesture, view.grid, view.game.player, view.now)
    if direction >= 0 then play.act(view, direction) end
  end
  play.updateLevelChange(view)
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
  if y < 52 or view.game.won or view.game.lost or pip.active(view) or (view.finale and view.finale.walk) then
    return
  end
  local gesture = { x = x, y = y }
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
  if not gesture then return end
  if view.pad then
    local direction = padDirection(view, x, y)
    if direction >= 0 and gesture.direction and direction ~= gesture.direction then
      gesture.direction = direction
      gesture.nextStep = view.now + controls.REPEAT_SECONDS
      play.act(view, direction)
    end
    gesture.outside = direction ~= gesture.direction
  else
    local direction = controls.drag(gesture, view.grid, x, y)
    if direction >= 0 then
      play.act(view, direction)
    end
  end
end

function play.release(view, x, y)
  local gesture = view.gesture
  view.gesture = nil
  if gesture and not view.pad then
    local direction, fire = controls.release(gesture, view.grid, view.game.player, x, y)
    if direction >= 0 or fire then
      play.act(view, direction)
    end
  end
end

local padArms = { { 0, 1, "‹" }, { 1, 0, "⌃" }, { 2, 1, "›" }, { 1, 2, "⌄" } }
local function drawPad(view)
  -- A resize or rotation creates a new play grid. Only pointer and hold
  -- feedback change while the same grid stays on screen.
  local pad = view.grid.pad
  if not pad then
    local size = math.min(154, math.min(view.width, view.height - 52) * 0.4)
    pad = { x = 16, y = view.height - size - 16, size = size, unit = size / 3 }
    for index, arm in ipairs(padArms) do
      pad[index] = { x = pad.x + pad.unit * arm[1], y = pad.y + pad.unit * arm[2], label = arm[3],
        direction = orientation.BoardEngineDirection(index - 1, view.grid.landscape) }
    end
    view.grid.pad = pad
  end
  view.padBounds = pad
  local gesture = view.gesture
  local interactive = view.page == "play" and not pip.active(view) and (not view.pointer or gesture)
  local hovered = interactive and view.mouseX and padDirection(view, view.mouseX, view.mouseY) or -1
  view.padHover = hovered >= 0
  for _, arm in ipairs(pad) do
    local left, top, direction, unit = arm.x, arm.y, arm.direction, pad.unit
    local pressed = gesture and not gesture.outside and gesture.direction == direction
    local fill = pressed and 0x211430 or hovered == direction and 0x72508d or 0x372750
    theme.box(left, top, unit, unit, fill, 0xffd17c, 13, pressed and 1 or 0.78)
    theme.text(arm.label, left, top, unit, unit, 24, "center", 0xffedb5)
  end
end

local secretLabels = { [levels.CHEST_LEVEL] = "29a", [levels.SHOVEY_SECRET_UP] = "175a", [levels.SHOVEY_SECRET_DOWN] = "175b" }

local function paintSurround(view)
  local grid = view.grid
  local x, y = grid.x, grid.y
  local w, h = grid.columns * grid.cell, grid.rows * grid.cell
  -- Only paint the garden when there is space beside the board.
  if x > 18 or y > 70 then frame.garden(view)
  else theme.box(0, 0, view.width, view.height, 0x18112b) end
  theme.box(x - 6, y - 3, w + 12, h + 10, 0x170e20, 0x9f5b34, 6)
  theme.box(x - 4, y - 2, w + 8, h + 6, 0x743d23, 0xffcf76, 4)
  theme.box(0, 0, view.width, 51, 0x241937)
  theme.box(0, 49, view.width, 2, 0xbb773d)
end

local function tool(view, x, path, size, activate, dx, dy)
  theme.toolFrame(view, x, 4)
  theme.art(path, x + 22 - size / 2 + (dx or 0), 24 - size / 2 + (dy or 0), size, size)
  theme.hit(view, x, 4, 44, 44, activate, 13, path)
end

local function levelTitle(view, showingHint)
  local number = secretLabels[view.game.level] or tostring(view.game.level)
  local label = text("shovey_level") .. " " .. number
  local gap = view.grid.y - 52
  local above = gap >= 42 and (not showingHint or gap >= 90)
  local available = above and view.width - 32 or view.width - 268
  local center = above and view.width / 2 or (view.width - 56) / 2
  local y = above and 51 + math.floor(gap / 2) or 25
  local span = math.min(available, 180)
  if span < 76 then label = number end
  if span > 0 then
    theme.box(center - span / 2, y - 17, span, 34, 0x160e28, 0x8a5c48, 17)
    theme.text(label, center - span / 2 + 5, y - 17, span - 10, 34, 21, "center", 0xffe5a9, true)
    if available >= span + 48 then
      for side = -1, 1, 2 do
        local x = center + side * (span / 2 + 11)
        theme.color(0xffcc70)
        love.graphics.polygon("fill", x - 4, y, x, y - 6, x + 4, y, x, y + 6)
      end
    end
  end
end

function play.toolbar(view, actions, showingHint, displayCount)
  local width = view.width
  if view.mini then
    local button = math.min(92, (width - 24) / 3)
    theme.action(view, 8, 6, button, 40, text("shovey_levels"), actions.levels)
    theme.text(text("shovey_level") .. " " .. view.game.level .. " / " .. view.campaign.count,
      button + 10, 4, width - 2 * (button + 10), 44, 14, "center", 0xffe5a9, true)
    theme.action(view, width - button - 8, 6, button, 40, text("shovey_restart"), actions.restart)
    return
  end
  levelTitle(view, showingHint)
  tool(view, 8, art .. "back.png", 44, actions.back)
  tool(view, 56, "assets/shovey/shop/book.png", 36, actions.journal)
  tool(view, width - 156, art .. "restart.png", 42, actions.restart)
  tool(view, width - 104, art .. "hint.png", 38, actions.hint, -3, -2)
  local badge = math.min(40, 12 + #tostring(displayCount) * 7)
  theme.box(width - 56 - badge, 30, badge, 18, 0x951942, 0xffe5a9, 9)
  theme.text(tostring(displayCount), width - 56 - badge, 30, badge, 18, 14, "center", 0xffffff, true)
  tool(view, width - 52, "assets/shovey/shop/settings.png", 36, actions.settings)
end

-- The snapped board is opaque. Keep the static frame at viewport size so
-- garden sampling stays identical, and combine its margins with stable terrain during normal play.
-- Crossings expose the middle, so remove any old terrain once and draw the full frame.
function play.surround(view, actions, showingHint, displayCount, combine)
  local grid, width, height = view.grid, view.width, view.height
  if (view.edge and not combine) or grid.cell < 1 or not love.graphics.newCanvas or view.clip then
    paintSurround(view)
    if actions then play.toolbar(view, actions, showingHint, displayCount) end
    return
  end
  local level = actions and view.game.level
  local language = actions and locales.code()
  local frame = view.boardFrame
  local target = love.graphics.getCanvas()
  local dpi = target and target:getDPIScale() or love.graphics.getDPIScale()
  local resize = not frame or frame.width ~= width or frame.height ~= height or frame.dpi ~= dpi
  if resize then
    local image = love.graphics.newCanvas(width, height, { dpiscale = dpi })
    image:setFilter("nearest", "nearest")
    frame = { image = image, width = width, height = height, dpi = dpi }
    view.boardFrame = frame
  end
  if resize or (view.edge and frame.terrainOwner) or frame.mini ~= view.mini or frame.actions ~= actions or frame.level ~= level or frame.language ~= language or
    frame.showingHint ~= showingHint or frame.displayCount ~= displayCount then
    frame.terrainOwner, frame.mini = nil, view.mini
    frame.actions, frame.level, frame.language = actions, level, language
    frame.showingHint, frame.displayCount, frame.buttons = showingHint, displayCount, nil
    frame.image:renderTo(function()
      paintSurround(view)
      if actions then
        local first = #view.targets + 1
        play.toolbar(view, actions, showingHint, displayCount)
        frame.buttons = {}
        for i = first, #view.targets do frame.buttons[#frame.buttons + 1] = view.targets[i] end
      end
    end)
  elseif frame.buttons then
    -- The player starts a fresh hit list each frame. Feedback stays live.
    for _, button in ipairs(frame.buttons) do view.targets[#view.targets + 1] = button end
  end
  if view.edge then
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(frame.image, 0, 0)
    return
  end
  if combine then return frame end
  -- Only a separately drawn board needs the four margin quads.
  if #frame == 0 then
    local image = frame.image
    local function margin(x, y, w, h)
      frame[#frame + 1] = { board.canvasRegion(image, x, y, w, h), x, y }
    end
    local x, y = grid.x, grid.y
    local right, bottom = x + grid.columns * grid.cell, y + grid.rows * grid.cell
    margin(0, 0, width, y)
    margin(0, bottom, width, height - bottom)
    margin(0, y, x, bottom - y)
    margin(right, y, width - right, bottom - y)
  end
  love.graphics.setColor(1, 1, 1, 1)
  for _, part in ipairs(frame) do
    love.graphics.draw(frame.image, part[1], part[2], part[3])
  end
end

local function playGrid(view)
  local width, height, grid = view.width, view.height, view.playGrid
  if not grid or grid.width ~= width or grid.height ~= height then
    grid = board.layout(8, 52, width - 16, height - 60, orientation.BoardLandscape(width - 16, height - 60), true)
    grid.width, grid.height, view.playGrid = width, height, grid
  end
  return grid
end

-- Works for up to SECONDS on the first picture of GAME, so that its board opens
-- at once. Answers whether all of it is ready.
local function prepareBoard(view, game, seconds, hidden)
  local grid, state = playGrid(view), view.preparedBoard
  if not state or state.game ~= game or state.ground ~= game.ground or state.moves ~= game.moves or state.grid ~= grid then
    state = { game = game, ground = game.ground, moves = game.moves, grid = grid, walls = {} }
    view.preparedBoard = state
  end
  local screen = view.web and { width = view.width, height = view.height, dpi = love.graphics.getDPIScale() }
  local start = love.timer.getTime()
  while not state.ready do
    state.ready = board.prepare(view.sheet, state, game, grid, state.walls, view.now, hidden, screen) ~= nil
    if seconds and love.timer.getTime() - start >= seconds then break end
  end
  return state.ready
end

-- The pictures a board needs first, then its result.
local firstArt = { art .. "back.png", "assets/shovey/shop/book.png", art .. "restart.png", art .. "hint.png",
  "assets/shovey/shop/settings.png", "assets/shovey/pip.png", art .. "levels.png", "assets/shovey/shop/coins.png" }

local function actionsOf(view)
  view.playActions = view.playActions or {
    back = function() view:back() end,
    journal = function() view:open("collectibles") end,
    restart = function() view:restart() end,
    hint = function() view:open("hints") end,
    settings = function() view:open("settings") end,
    levels = function() view:open("levels") end,
  }
  return view.playActions
end

-- Paints the frame and the toolbar of a board that opens next. Until then
-- nothing may draw the board on show.
local function prepareSurround(view, game)
  local shown, targets, grid = view.game, view.targets, view.grid
  view.game, view.targets, view.grid = game, {}, playGrid(view)
  play.surround(view, actionsOf(view), false, shop.hintCount(game.level, view.chest), true)
  view.game, view.targets, view.grid = shown, targets, grid
end

local function prepareGround(view, game)
  local prepared = view.preparedBoard
  if prepared and prepared.game == game and prepared.ready and view.boardFrame then
    board.paintGround(view.sheet, game, playGrid(view), prepared.layers, view.boardFrame)
  end
end

-- The prepared board becomes the board on show.
local function adoptBoard(view, game, landscape)
  local prepared = view.preparedBoard
  if prepared and not view.layers then
    if prepared.game == game and prepared.ground == game.ground and prepared.moves == game.moves and prepared.grid == playGrid(view) then
      prepareBoard(view, game, nil, true)
      view.layers, view.walls, view.boardLandscape = prepared.layers, prepared.walls, landscape
    end
    view.preparedBoard = nil
  end
end

-- A browser gets the board that Play opens ready behind the loading picture.
-- Answers whether nothing is left to do.
function play.prepareOpening(view)
  for _, path in ipairs(firstArt) do
    if not theme.cached(path) then
      theme.image(path)
      return false
    end
  end
  local level = view:latestLevel()
  local game = view.game
  if level ~= game.level or game.won then game = play.nextGame(view, level) end
  if not game or game.lost then return true end
  if not aheadHintFloor(view, level) then return false end
  -- A fresh profile has no board mark from restore. Compute it in the
  -- same small parts as Next, before Play needs its first checkpoint.
  if not progress.ShoveyMarkPart(view.campaign, level, view.hintFloorAhead) then return false end
  if not (prepareBoard(view, game, 0.01, true) and pip.lookAhead(view, game, 0.01)) then return false end
  if not result.prepareShared(view) then return false end
  local prepared = view.preparedBoard
  if not prepared.surround then
    prepareSurround(view, game)
    prepared.surround = true
    return false
  end
  prepareGround(view, game)
  return true
end

-- Behind the full cover, a new board gets ready in parts that each fit into a
-- frame.
local function stage(view)
  -- Loading the board and its first save have frames of their own.
  if view.staging == "loaded" then view.staging = "hint"; return end
  if view.stepRest or view.saveDue or view.proofDue then return end
  local game = view.game
  if view.staging == "hint" then
    findHintFloor(view)
    view.staging = "board"
  elseif view.staging == "board" then
    if prepareBoard(view, game, 0.008, true) and pip.lookAhead(view, game, 0.008) then view.staging = "toolbar" end
  elseif view.staging == "toolbar" then
    prepareSurround(view, game)
    view.staging = "ground"
  elseif view.staging == "ground" then
    prepareGround(view, game)
    adoptBoard(view, game, view.playGrid.landscape)
    view.staging = "pieces"
  elseif view.staging == "pieces" then
    -- The cover hides these pictures. Drawing them once loads their sprites.
    local layers = view.layers
    if layers then
      board.drawSailing(view.sheet, game, view.playGrid, layers, view.skin or 0, view.now)
      if layers.ready == nil then
        layers.ready, layers.unfinished = rules.ShoveyReady(game, layers.unfinished)
      end
    end
    pip.prepare(view)
    view.staging = "card"
  elseif view.staging == "card" then
    if not pip.active(view) or pip.prepareCard(view) then view.staging = "step" end
  else
    local start = love.timer.getTime()
    repeat
      if play.prepareStep(view) then view.staging = nil end
    until not view.staging or love.timer.getTime() - start >= 0.004
  end
end

-- The game of a level that opens next, loaded ahead. With PARTS this loads one
-- part of it and answers nothing until it is ready.
function play.nextGame(view, level, parts)
  local ahead = view.gameAhead
  if not ahead or ahead.level ~= level or ahead.campaign ~= view.campaign then
    ahead = { level = level, campaign = view.campaign, game = {}, part = {} }
    view.gameAhead = ahead
  end
  while not ahead.ready do
    local loaded = engine.ShoveyLoadPart(view.campaign, ahead.part, ahead.game, level)
    if loaded == false then view.gameAhead = nil; return end
    ahead.ready = loaded
    if parts then return end
  end
  return ahead.game
end

-- While a won board or its result is on show, the next level gets ready, a part
-- in each frame that has nothing to save.
function play.prepareNext(view)
  local game = view.game
  if not game.won or view.secretParent or secret.key(game.level) or game.level >= view.campaign.count or
    view.saveDue or view.proofDue or view.stepRest or view.slide or view.painting then return end
  local level = game.level + 1
  local following = play.nextGame(view, level, true)
  if not following then return end
  local ahead = view.gameAhead
  if not ahead.marked then ahead.marked = progress.ShoveyMarkPart(view.campaign, level, ahead.part)
  elseif not aheadHintFloor(view, level) then return
  -- Its walls take several frames of a phone at once: wait until the stars have landed.
  elseif play.resultVisible(view) and view.resultGame == game and view.now - view.resultAt >= result.DONE and
    prepareBoard(view, following, 0.003, true) and pip.lookAhead(view, following, 0.003) then
    if not ahead.surround then
      ahead.surround = true
      prepareSurround(view, following)
    else prepareGround(view, following) end
  end
end

-- The shot button shows a target: a ring with four marks and a red centre.
local function drawAim(x, y, size)
  local ring, inner, outer = size * 0.25, size * 0.15, size * 0.35
  love.graphics.push("all")
  theme.color(0xfff2d0)
  love.graphics.setLineWidth(size * 0.055)
  love.graphics.circle("line", x, y, ring)
  for side = -1, 1, 2 do
    love.graphics.line(x + side * inner, y, x + side * outer, y)
    love.graphics.line(x, y + side * inner, x, y + side * outer)
  end
  theme.color(0xff5a4d)
  love.graphics.circle("fill", x, y, size * 0.07)
  love.graphics.pop()
end

function play.draw(view)
  local width, height = view.width, view.height
  local game = view.game
  local grid = playGrid(view)
  grid.crossing, view.grid = nil, grid
  local landscape = grid.landscape
  local state = view.effects
  local animating = (game.won or game.lost) and state and effects.active(state, view.now)
  if game.level == view.campaign.count and finale.draw(view, view.grid) then return end
  if play.resultVisible(view, animating) then
    result.draw(view)
    return
  end
  local showingHint = view.hintFoundAt and view.now - view.hintFoundAt < 2.6
  local actions = actionsOf(view)
  if view.staging then
    stage(view)
    view.targets = {}
    theme.box(0, 0, width, height, view.cover)
    return
  end
  local backdrop
  if view.mini then
    backdrop = play.surround(view, actions, false, view.campaign.count, true)
  else
    backdrop = play.surround(view, actions, not not showingHint, shop.hintCount(game.level, view.chest), true)
  end
  adoptBoard(view, game, landscape)
  if not view.layers or landscape ~= view.boardLandscape then
    view.walls = view.walls or {}
    view.layers = board.layers(game, view.now, landscape, view.walls)
    view.layers.changes = 0
    view.boardLandscape = landscape
  elseif view.layers.lava or #view.layers.animated > 0 then
    board.animate(view.layers, game, view.now, landscape)
  end
  if view.layers.ready == nil then
    view.layers.ready, view.layers.unfinished = rules.ShoveyReady(game, view.layers.unfinished)
  end
  local ready = not game.lost and view.layers.ready
  local armed = not game.lost and bit.band(game.powers, rules.SHOVEY_AMMO) ~= 0
  if view.edge then
    local edge = view.edge
    view.grid.crossing = true
    local slide = math.min(1, (view.now - edge.crossedAt) / 0.55)
    local direction = landscape and (edge.direction + 3) % 4 or edge.direction
    local dx = direction == 0 and -(view.grid.columns * view.grid.cell) or (direction == 2 and (view.grid.columns * view.grid.cell) or 0)
    local dy = direction == 1 and -(view.grid.rows * view.grid.cell) or (direction == 3 and (view.grid.rows * view.grid.cell) or 0)
    love.graphics.setScissor(0, 52, width, height - 52)
    love.graphics.push()
    local offset = landscape and -dy or dx
    grid.slideOffset = -slide * offset
    love.graphics.translate(-slide * dx, -slide * dy)
    board.draw(view.sheet, edge.previous, view.grid, board.crossingLayers(edge, view.now, landscape), view.skin or 0, true, view.now)
    love.graphics.translate(dx, dy)
    grid.slideOffset = (1 - slide) * offset
    board.draw(view.sheet, game, view.grid, view.layers, view.skin or 0, true, view.now)
    grid.slideOffset = nil
    love.graphics.pop()
    love.graphics.setScissor()
  else
    -- Animal deadlines keep the state alive even when nothing is moving.
    local hit = state and (state.impact or state.shock)
    local pose = state and (hit or state.fall or state.portal) and effects.playerPose(state, game.player, view.now)
    local glides = state and next(state.glides) and effects.glides(state, view.now)
    board.draw(view.sheet, game, view.grid, view.layers, view.skin or 0, true, view.now, nil, pose, glides, ready, backdrop)
    -- Shooter warnings and aim can appear before the first effect is recorded.
    if armed or not game.noShooters or hit or (state and #state.list > 0) then
      effects.draw(view.sheet, view.grid, state, game, view.now)
    end
  end
  if game.level == levels.CHEST_LEVEL and not view.edge then
    local left, top = board.cellPosition(view.grid, secret.CHEST_CELL)
    local size = view.grid.cell
    local image = ({ "chest-closed", "chest-open", "chest-empty" })[view.rewards.chest + 1]
    love.graphics.setColor(1, 1, 1, 1)
    atlas.draw(view.sheet, image, landscape, left, top, size, size)
    if view.rewards.chest > 0 then
      theme.hit(view, left, top, size, size, function() rewards.open(view.rewards, "chest", view.now) end, 0, text("shovey_chest_found"))
    end
  end
  local hint = view.hint
  if hint and hint.accepted and not hint.departed and hint.target.level == game.level then
    -- Keep the pulse live without comparing all 240 cells on every frame.
    -- Moves and wandering invalidate retained layers. Slides and block ticks replace them.
    if view.layers.hintTarget ~= hint.target then
      hint.departed = not hints.same(hint.target, game, true)
      view.layers.hintTarget = hint.target
    end
    if not hint.departed and not hint.restart and hint.focus and hint.focus >= 0 then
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
  local index = collectibles.onLevel[game.level] and
    collectibles.available(game.level, attemptOwner(view), view.pendingCollectible, nil, view.now)
  local item = collectibles.items[index]
  if item and
    item.cell ~= game.player and game.objects[item.cell] == 0 and
    not rules.ShoveySolidDecor(game.decorations[item.cell]) and rules.ShoveyFloorAllows(game, item.cell, 10) then
    local x, y = board.cellPosition(view.grid, item.cell)
    local size = view.grid.cell
    local inset = size * 0.12
    local bob = math.sin(view.now * 3) * size * 0.05
    theme.art(item.icon, x + inset, y + inset + bob, size - inset * 2, size - inset * 2)
  end
  local shade = levelChange.shade(levelChange.elapsed(view.now, view.secretWonAt or view.wonAt),
    levelChange.elapsed(view.now, view.enteredAt))
  -- The result has a bright page. Its board fades into that page and the next
  -- board out of it, without a dark picture in between.
  local cover = shade > 0 and not view.secretWonAt and
    (view.wonAt and game.level < view.campaign.count and theme.background or not view.wonAt and view.cover) or nil
  if shade > 0 and not cover then
    theme.box(8, 52, width - 16, height - 60, 0x18112b, nil, nil, shade / levelChange.FULL)
  end
  if game.lost and not animating then
    view.targets = {}
    theme.box(0, 0, width, height, 0x0c1819, nil, nil, 0.52)
    local card = math.min(width - 24, 308)
    local x, y = (width - card) / 2, (height - 120) / 2
    theme.box(x, y, card, 120, theme.background, theme.border, 15)
    theme.text(text("shovey_lost"), x + 12, y + 9, card - 24, 49, 20)
    theme.action(view, x + 16, y + 62, card - 32, 43, text("shovey_restart"), actions.restart)
  elseif view.pad and not game.lost then
    drawPad(view)
  end
  if armed then
    local size = math.min(104, math.max(64, math.min(width, height) * 0.17))
    local x, y = width - size - 16, height - size - 16
    local pulse = 0.5 + 0.5 * math.sin(view.now * 4)
    theme.color(0xffe296, (40 + 50 * pulse) / 255)
    love.graphics.circle("fill", x + size / 2, y + size / 2, size * (0.58 + 0.06 * pulse))
    theme.box(x, y, size, size, 0x372750, 0xffe296, size / 2, 0.78)
    drawAim(x + size / 2, y + size / 2, size)
    theme.hit(view, x, y, size, size, function() play.act(view, -1) end, size / 2, "fire")
  end
  if not view.offerControls or view.controlsChosen then pip.draw(view, ready) end
  if cover then theme.box(0, 0, width, height, cover, nil, nil, shade / levelChange.FULL) end
  if view.enterStarts then view.enterStarts = view.enterStarts - 1 end
  if view.saveFailed or view.checkpointFlushFailed then
    theme.text(text("shovey_save_failed"), 16, height - 28, width - 32, 24, 14)
  end
  book.toast(view)
  if showingHint then
    theme.text("+1 " .. text("shovey_hint"), 12, math.max(54, view.grid.y - 28), width - 24, 28, 18)
  end
end

return play
