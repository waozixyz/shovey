local guide = require("./guide")
local theme = require("../ui/shovey_theme")
local board = require("../play/shovey_board")
local engine = require("../puzzle/engine")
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

function pip.prepare(view)
  local game = view.game
  if game.level < 1 or game.level > view.campaign.count or game.won then return end
  if not view.guide then
    local state = { seen = guide.decode(love.filesystem.read(record)) or {} }
    local before = guide.encode(state.seen)
    for level = 1, progress.ShoveyHighestUnlocked(view.campaign, view.progress) - 1 do
      local earlier = {}
      if engine.ShoveyLoad(view.campaign, earlier, level) then see(state, guide.topics(earlier)) end
    end
    if game.moves > 0 then see(state, guide.topics(game)) end
    view.guide = state
    if guide.encode(state.seen) ~= before then save(view) end
  end
  local state = view.guide
  if state.level ~= game.level then
    state.level, state.pending, state.waiting = game.level, {}, false
    if game.moves == 0 and not game.lost then
      for topic, present in pairs(guide.topics(game)) do
        if present and not state.seen[topic] then
          if topic == 28 then state.waiting = true else state.pending[topic] = true end
        end
      end
    end
  end
  if state.waiting then
    local near = guide.focus(game, 28)
    if near >= 0 and guide.steps(game.player, near) <= 2 then
      state.waiting, state.pending[28] = false, not state.seen[28]
    end
  end
  if game.lost then state.pending[27] = not state.seen[27] end
  state.next = nil
  for topic = 0, #guide.keys do
    if state.pending[topic] then state.next = topic; break end
  end
end

function pip.active(view)
  return view.guide and view.guide.next ~= nil and not view.game.won
end

function pip.acknowledge(view)
  if not pip.active(view) then return end
  local state = view.guide
  local topic = state.next
  state.pending[topic] = nil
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
  state.pending = guide.topics(view.game)
  if view.game.level > 1 then state.pending[0] = nil end
  if view.game.lost then state.pending[27] = true end
  local empty = true
  for _, present in pairs(state.pending) do empty = empty and not present end
  if empty then state.pending[0] = true end
  pip.prepare(view)
end

local function overlaps(x, y, width, height, left, top, size)
  return x - 8 < left + size and x + width + 4 > left and y - 4 < top + size and y + height + 10 > top
end

function pip.draw(view, hasStatus)
  if not pip.active(view) or view.page ~= "play" then return end
  local topic = view.guide.next
  local label = text(guide.keys[topic])
  local width = view.width > 504 and 480 or view.width - 24
  local _, lines = theme.font(15):getWrap(label, width - 122)
  local textHeight = #lines * theme.font(15):getHeight()
  local x, height = view.width - width - 12, math.max(124, textHeight + 78)
  local clear = hasStatus and 92 or 56
  local y = math.max(clear, view.height - height - 12)
  local focus = guide.focus(view.game, topic)
  local pulse = 0.5 + 0.5 * math.sin(view.now * 4)
  if focus >= 0 then
    local left, top = board.cellPosition(view.grid, focus)
    local size = view.grid.cell
    if overlaps(x, y, width, height, left, top, size) and not overlaps(x, clear, width, height, left, top, size) then y = clear end
    theme.box(left, top, size, size, 0xcff28b, nil, 6, (24 + 40 * pulse) / 255)
    for ring = 0, 4 do
      local grow = ring * (1.5 + 1.5 * pulse)
      theme.color(0xcff28b, (1 - ring * 50 / 255) * (0.55 + 0.45 * pulse))
      love.graphics.rectangle("line", left - grow, top - grow, size + grow * 2, size + grow * 2, 6 + grow, 6 + grow)
    end
  end
  theme.hit(view, 0, 52, view.width, view.height - 52, function() pip.acknowledge(view) end, false, "guide-backdrop")
  theme.box(x + 68, y, width - 68, height, theme.base, theme.selected, 18)
  theme.text(label, x + 108, y + 16, width - 122, 20, 15, "left")
  theme.art("assets/shovey/pip.png", x - 4, y + height - 112 + math.sin(view.now * 2) * 2.5, 110, 116)
  local glow, buttonX, buttonY = 3 + 4 * pulse, x + width - 112, y + height - 48
  theme.box(buttonX - glow, buttonY - glow, 96 + glow * 2, 38 + glow * 2, 0x34b930, nil, 12 + glow, (50 + 70 * pulse) / 255)
  theme.box(buttonX, buttonY, 96, 38, theme.selected, nil, 12)
  theme.text(text("shovey_friend_continue"), buttonX + 4, buttonY, 88, 38, 16, "center", theme.selectedText, true)
  theme.hit(view, buttonX, buttonY, 96, 38, function() pip.acknowledge(view) end, 12, "guide-continue")
end

return pip
