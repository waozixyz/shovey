local guide = require("./guide")
local theme = require("../ui/shovey_theme")
local board = require("../play/shovey_board")
local levels = require("../puzzle/levels")
local rules = require("../puzzle/rules")
local orientation = require("../ui/orientation")
local progress = require("../profile/progress")
local text = require("../i18n/locales").text
local pip = {}
local record = "local.guide.seen"

local function save(view)
  if not love.filesystem.write(record, guide.encode(view.guide.seen)) then
    view.saveFailed = true
  elseif view.flushCheckpoint then
    view.checkpointFlushAt = view.checkpointFlushAt or view.now + 0.5
  end
end

local function see(state, topics)
  for topic, present in pairs(topics) do
    if present then state.seen[topic] = true end
  end
end

-- Whether the player knows a lesson: from Pip, or from an earlier level. The
-- nearest levels are the likeliest to have it. With a DEADLINE the search goes on
-- where it stopped, and answers nothing until it is over.
local function known(view, topic, deadline)
  local state = view.guide
  if state.seen[topic] or state.new[topic] then return state.seen[topic] == true end
  for level = state.search[topic] or state.earlier, 1, -1 do
    if guide.teaches(levels.ShoveyLevelData(view.campaign, level), topic) then
      state.seen[topic], state.found = true, true
      return true
    end
    state.search[topic] = level - 1
    if deadline and love.timer.getTime() >= deadline then return end
  end
  state.new[topic] = true
  return false
end

local function openGuide(view, game)
  if not view.guide then
    local state = { seen = guide.decode(love.filesystem.read(record)) or {}, new = {}, search = {},
      earlier = progress.ShoveyHighestUnlocked(view.campaign, view.progress) - 1 }
    if game.moves > 0 then
      local before = guide.encode(state.seen)
      see(state, guide.topics(game))
      state.found = guide.encode(state.seen) ~= before
    end
    view.guide = state
  end
  local state = view.guide
  if state.level == nil then
    -- Progress from the account can arrive before the first board shows.
    local earlier = progress.ShoveyHighestUnlocked(view.campaign, view.progress) - 1
    if earlier > state.earlier then state.earlier, state.new, state.search = earlier, {}, {} end
  end
  return state
end

-- Looks up what the lessons of GAME need, for up to SECONDS, before its board
-- shows. Answers whether all of them are answered.
function pip.lookAhead(view, game, seconds)
  local deadline = love.timer.getTime() + seconds
  local state = openGuide(view, game)
  if game.moves > 0 or game.lost then return true end
  local ahead = state.ahead
  if not ahead or ahead.game ~= game then
    ahead = { game = game, topics = guide.topics(game) }
    state.ahead = ahead
  end
  for topic, present in pairs(ahead.topics) do
    if present and known(view, topic, deadline) == nil then return false end
  end
  return true
end

function pip.prepare(view)
  local game = view.game
  if game.level < 1 or game.level > view.campaign.count or game.won then return end
  local state = openGuide(view, game)
  -- Idle frames have no new lesson. Recheck door proximity only after
  -- movement or an explicit change to the pending lessons.
  if state.prepared and state.level == game.level and state.lost == game.lost and
      (not state.waiting or state.player == game.player) then return end
  state.prepared, state.lost, state.player = true, game.lost, game.player
  state.highlight = nil
  if state.level ~= game.level then
    state.level, state.pending, state.waiting = game.level, {}, false
    state.opening, state.openingGround = nil, nil
    if game.moves == 0 and not game.lost then
      local topics = state.ahead and state.ahead.game == game and state.ahead.topics or guide.topics(game)
      state.ahead = nil
      -- Walking and wandering animals preserve the kinds of pieces present.
      -- A reload replaces ground, and moving blocks can change terrain on a tick.
      if game.noBlocks then state.opening, state.openingGround = topics, game.ground end
      for topic, present in pairs(topics) do
        if present and not known(view, topic) then
          if topic == 28 then state.waiting = true else state.pending[topic] = true end
        end
      end
    end
  end
  if state.waiting then
    local near = guide.focus(game, 28)
    if near >= 0 and guide.steps(game.player, near) <= 2 then
      state.waiting, state.pending[28] = false, not known(view, 28)
    end
  end
  if game.lost then state.pending[27] = not known(view, 27) end
  state.next = nil
  for topic = 0, #guide.keys do
    if state.pending[topic] then state.next = topic; break end
  end
  if state.found then
    state.found = nil
    save(view)
  end
end

function pip.active(view)
  return view.guide and view.guide.next ~= nil and not view.game.won
end

function pip.complete(view, topics)
  local state = view.guide
  if not state or state.level ~= view.game.level then return end
  local changed = false
  for topic, completed in pairs(topics) do
    if completed then
      state.pending[topic] = nil
      if topic == 28 then state.waiting = false end
      if not state.seen[topic] then state.seen[topic], changed = true, true end
    end
  end
  if changed then save(view) end
  state.next, state.prepared = nil, false
  pip.prepare(view)
end

function pip.observe(view, before, after, changes)
  if view.mini then return end
  local state = view.guide
  if not state or state.level ~= after.level then return end
  -- A plain walk into the exit passes the same board twice. A mechanic
  -- action passes a separate before state even when it mutates ground in place.
  local opening = before == after and after.won and state.openingGround == after.ground and state.opening
  state.opening, state.openingGround = nil, nil
  pip.complete(view, opening or guide.completed(before, after, changes))
end

function pip.acknowledge(view)
  if not pip.active(view) then return end
  local state = view.guide
  local topic = state.next
  state.pending[topic], state.prepared = nil, false
  if not state.seen[topic] then
    state.seen[topic] = true
    save(view)
  end
  pip.prepare(view)
end

function pip.replay(view)
  pip.prepare(view)
  local state = view.guide
  if not state or state.level ~= view.game.level then return end
  state.pending, state.prepared = guide.topics(view.game), false
  if view.game.level > 1 then state.pending[0] = nil end
  if view.game.lost then state.pending[27] = true end
  local empty = true
  for _, present in pairs(state.pending) do empty = empty and not present end
  if empty then state.pending[0] = true end
  pip.prepare(view)
end

-- Grow past outside corners, stop flush on straight edges, and pull back at
-- inside corners so the glow lines meet without crossing.
local function corner(cell, seen, a, b)
  if not cell[a] and not cell[b] then return 1 end
  if (cell[a] and seen[cell[a]][b]) or (cell[b] and seen[cell[b]][a]) then return -1 end
  return 0
end

local function focusBounds(game, grid, topic, focus)
  local left, top = board.cellPosition(grid, focus)
  local size = grid.cell
  -- The boat is larger than its place on the board.
  if game.ground[focus] == rules.SHOVEY_BOAT then return board.boatBounds(grid, focus) end
  if topic ~= 29 or not guide.abyss(game, focus) then return left, top, size, size end

  -- Follow only shared sides, keeping neighbors in display order.
  local right, bottom = left, top
  local cells = { { at = focus } }
  local seen = { [focus] = cells[1] }
  local head = 1
  while head <= #cells do
    local cell = cells[head]
    head = head + 1
    cell.x, cell.y = board.cellPosition(grid, cell.at)
    left, top = math.min(left, cell.x), math.min(top, cell.y)
    right, bottom = math.max(right, cell.x), math.max(bottom, cell.y)
    for side = 0, 3 do
      local at = rules.ShoveyNeighbor(cell.at, orientation.BoardEngineDirection(side, grid.landscape))
      if guide.abyss(game, at) then
        cell[side] = at
        if not seen[at] then
          seen[at] = { at = at }
          cells[#cells + 1] = seen[at]
        end
      end
    end
  end
  local width, height = right - left + size, bottom - top + size
  if width * height == #cells * size * size then return left, top, width, height end
  for _, cell in ipairs(cells) do
    cell.nw, cell.ne = corner(cell, seen, 0, 1), corner(cell, seen, 1, 2)
    cell.sw, cell.se = corner(cell, seen, 0, 3), corner(cell, seen, 3, 2)
  end
  return left, top, width, height, cells
end

local function overlaps(x, y, width, height, left, top, w, h)
  return x - 8 < left + w and x + width + 4 > left and y - 4 < top + h and y + height + 10 > top
end

local function highlight(left, top, width, height, cells, size, pulse)
  local alpha = (24 + 40 * pulse) / 255
  if cells then
    -- On irregular pits leave safe ground clear and omit interior seams.
    theme.color(0xcff28b, alpha)
    for _, cell in ipairs(cells) do love.graphics.rectangle("fill", cell.x, cell.y, size, size) end
  else
    theme.box(left, top, width, height, 0xcff28b, nil, 6, alpha)
  end
  local strength, setColor, rectangle = 0.55 + 0.45 * pulse, love.graphics.setColor, love.graphics.rectangle
  for ring = 0, 4 do
    local grow = ring * (1.5 + 1.5 * pulse)
    setColor(207 / 255, 242 / 255, 139 / 255, (1 - ring * 50 / 255) * strength)
    if cells then
      grow = math.min(grow, size * 0.45)
      for _, cell in ipairs(cells) do
        local x, y, r, b = cell.x, cell.y, cell.x + size, cell.y + size
        local nw, ne, sw, se = cell.nw * grow, cell.ne * grow, cell.sw * grow, cell.se * grow
        if not cell[0] then love.graphics.line(x - grow, y - nw, x - grow, b + sw) end
        if not cell[1] then love.graphics.line(x - nw, y - grow, r + ne, y - grow) end
        if not cell[2] then love.graphics.line(r + grow, y - ne, r + grow, b + se) end
        if not cell[3] then love.graphics.line(x - sw, b + grow, r + se, b + grow) end
      end
    else
      rectangle("line", left - grow, top - grow, width + grow * 2, height + grow * 2, 6 + grow, 6 + grow)
    end
  end
end

-- The still parts of the card at its top left corner: the bubble with its text,
-- and the button.
local function paintBubble(width, height, label)
  theme.box(68, 4, width - 68, height, 0x28162f, nil, 18)
  theme.box(68, 0, width - 68, height, 0xffedc6, 0xe79e4e, 18)
  theme.text(label, 108, 16, width - 122, 20, 15, "left", 0x482840)
end

local function paintButton(label)
  theme.box(0, 0, 96, 38, 0x693585, 0xffc46c, 16)
  theme.text(label, 4, 0, 88, 38, 16, "center", theme.selectedText, true)
end

-- Paint them once and draw them as pictures while they stay the same.
local function drawPart(picture, x, y)
  if type(picture) == "function" then theme.drawPicture(picture, x, y); return end
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.draw(picture, x, y)
  love.graphics.setBlendMode("alpha")
end

-- Paints the still parts of the card, one per call in a browser. Answers whether
-- all are painted.
function pip.prepareCard(view)
  local label = text(guide.keys[view.guide.next])
  local width = view.width > 504 and 480 or view.width - 24
  local font, layout, dpi = theme.font(15), view.guide.layout, love.graphics.getDPIScale()
  if not layout or layout.label ~= label or layout.width ~= width or layout.font ~= font or layout.dpi ~= dpi then
    local _, lines = font:getWrap(label, width - 122)
    local height = math.max(124, #lines * font:getHeight() + 78)
    local action = text("shovey_friend_continue")
    layout = { label = label, width = width, font = font, dpi = dpi, height = height, action = action }
    view.guide.layout = layout
  end
  if layout.button then return layout end
  if not layout.bubble then
    layout.bubble = theme.picture(math.ceil(width), math.ceil(layout.height) + 5, function() paintBubble(width, layout.height, label) end)
    if view.web then return end
  end
  layout.button = theme.picture(96, 38, function() paintButton(layout.action) end)
  if not view.web then return layout end
end

function pip.draw(view, hasStatus)
  if not pip.active(view) or view.page ~= "play" then return end
  -- A board that just opened has enough to paint in its first picture. The card
  -- follows in the next one.
  if view.enteredAt and view.guide.openedGame ~= view.game then
    view.guide.openedGame = view.game
    theme.hit(view, 0, 52, view.width, view.height - 52, function() pip.acknowledge(view) end, false, "guide-backdrop")
    return
  end
  local topic = view.guide.next
  local layout = pip.prepareCard(view)
  if not layout then
    theme.hit(view, 0, 52, view.width, view.height - 52, function() pip.acknowledge(view) end, false, "guide-backdrop")
    return
  end
  local width = layout.width
  local x, height = view.width - width - 12, layout.height
  local clear = hasStatus and 92 or 56
  local y = math.max(clear, view.height - height - 12)
  -- The glow pulses every frame, but its bounds follow the board layers.
  local layers, game = view.layers, view.game
  local area = view.guide.highlight
  if not area or area.topic ~= topic or area.grid ~= view.grid or area.game ~= game or
      area.player ~= game.player or area.layers ~= layers or
      (layers and (area.changes ~= layers.changes or area.steps ~= layers.steps)) then
    area = { topic = topic, grid = view.grid, game = game, player = game.player, layers = layers,
      changes = layers and layers.changes, steps = layers and layers.steps }
    local focus = guide.focus(game, topic)
    if focus >= 0 then
      area.x, area.y, area.w, area.h, area.cells = focusBounds(game, view.grid, topic, focus)
    end
    view.guide.highlight = area
  end
  local pulse = 0.5 + 0.5 * math.sin(view.now * 4)
  if area.x then
    local left, top, w, h, cells = area.x, area.y, area.w, area.h, area.cells
    if overlaps(x, y, width, height, left, top, w, h) and not overlaps(x, clear, width, height, left, top, w, h) then y = clear end
    highlight(left, top, w, h, cells, view.grid.cell, pulse)
  end
  local targets, first = view.targets, #view.targets
  local areas = layout.areas
  if areas and areas.y == y and areas.height == view.height and areas.view == view.width and areas.clip == view.clip then
    targets[first + 1] = areas[1]
  else
    areas = { y = y, height = view.height, view = view.width, clip = view.clip }
    layout.areas = areas
    theme.hit(view, 0, 52, view.width, view.height - 52, function() pip.acknowledge(view) end, false, "guide-backdrop")
    areas[1] = targets[first + 1]
  end
  drawPart(layout.bubble, x, y)
  theme.art("assets/shovey/pip.png", x - 4, y + height - 112 + math.sin(view.now * 2) * 2.5, 110, 116)
  local glow, buttonX, buttonY = 3 + 4 * pulse, x + width - 112, y + height - 48
  theme.box(buttonX - glow, buttonY - glow, 96 + glow * 2, 38 + glow * 2, 0xd28a32, nil, 12 + glow, (50 + 70 * pulse) / 255)
  drawPart(layout.button, buttonX, buttonY)
  if areas[2] then targets[first + 2] = areas[2]
  else
    theme.hit(view, buttonX, buttonY, 96, 38, function() pip.acknowledge(view) end, 12, "guide-continue")
    areas[2] = targets[first + 2]
  end
end

return pip
