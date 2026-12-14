local hints = require("./hints")
local guide = require("./guide")
local pieces = require("../puzzle/pieces")
local wallet = require("../shop/shop_state")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local view = {}
local direction = { [0] = "left", "up", "right", "down" }
local arrow = { [0] = "←", "↑", "→", "↓" }

function view.open(game)
  local hint = game.hint
  local level = game.game.level
  if level > 0 then wallet.load() end
  if hint and (hint.target.level ~= game.game.level or not hints.same(hint.target, game.game, true)) then
    game.hint, hint = nil, nil
  end
  local authored = level > 0 and (game.campaign.solutions[level] or "") ~= ""
  game.hintEmpty = not hint and authored and wallet.hintFree(level) + wallet.hintBank() == 0
  if not hint and not game.hintEmpty then
    game.hint = hints.start(game.campaign, game.game)
  end
end

function view.update(game)
  local hint = game.hint
  if not hint or hint.accepted or hint.failed then
    return
  end
  hints.step(hint)
  if hint.status == "ready" then
    local authored = game.game.level > 0 and (game.campaign.solutions[game.game.level] or "") ~= ""
    hint.accepted = hint.topics or hint.restart or not authored or wallet.hintUse(game.game.level)
    hint.failed = not hint.accepted
  end
end

local function message(hint)
  local lines = {}
  if hint.topics then
    lines[#lines + 1] = text("shovey_hint_board")
    for _, topic in ipairs(hint.topics) do lines[#lines + 1] = text(guide.keys[topic]) end
  else
    if hint.restart then lines[#lines + 1] = text("shovey_hint_restart") end
    lines[#lines + 1] = text("shovey_hint_target") .. " " .. text(pieces.ShoveyPieceKey(hint.kind))
    lines[#lines + 1] = text(guide.keys[hint.topic])
    lines[#lines + 1] = "\n" .. text("shovey_hint_next")
  end
  return table.concat(lines, "\n")
end

local function moveLayout(preview, landscape, caption, width, size)
  local font = theme.font(size)
  local _, lines = font:getWrap(caption, width)
  local x, y = 0, 69 + #lines * font:getHeight()
  local moves, index = {}, 1
  while index <= #preview do
    local action = string.sub(preview, index, index)
    local run = 1
    while string.sub(preview, index + run, index + run) == action do run = run + 1 end
    local side = tonumber(action)
    if side and landscape then side = (side + 3) % 4 end
    local key = direction[side] or (action == "f" and "throw" or "wait")
    local label = text("shovey_hint_" .. key)
    -- The catalogs prefix directions with an arrow the web font cannot draw.
    if side then label = string.gsub(label, "^" .. arrow[side] .. "%s*", "") end
    if run > 1 then label = label .. " ×" .. run end
    local labelWidth = font:getWidth(label) + 2
    if x > 0 and x + 26 + labelWidth > width then x, y = 0, y + 28 end
    moves[#moves + 1] = { x = x, y = y, label = label, width = labelWidth, side = side, key = key }
    x, index = x + 40 + labelWidth, index + run
  end
  return moves, y + 36
end

local function moveIcon(x, y, move)
  theme.box(x, y, 20, 20, theme.selected, nil, 5)
  theme.color(theme.selectedText)
  if move.side then
    love.graphics.push()
    love.graphics.translate(x + 10, y + 10)
    love.graphics.rotate((move.side - 2) * math.pi / 2)
    love.graphics.rectangle("fill", -6, -1.5, 7, 3)
    love.graphics.polygon("fill", 0, -6, 7, 0, 0, 6)
    love.graphics.pop()
  elseif move.key == "throw" then
    love.graphics.circle("fill", x + 13, y + 8, 4)
    love.graphics.rectangle("fill", x + 3, y + 8, 4, 2)
    love.graphics.rectangle("fill", x + 5, y + 13, 7, 2)
  else
    love.graphics.rectangle("fill", x + 5, y + 5, 3, 10)
    love.graphics.rectangle("fill", x + 12, y + 5, 3, 10)
  end
end

function view.draw(game, source)
  source = source or game
  local hint = source.hint
  local width = math.min(game.width - 32, 520)
  local height = math.min(game.height - 56, 300)
  local moves, size = {}, 17
  local caption = text("shovey_hint_unavailable")
  if source.hintEmpty then caption = text("shovey_hint_empty")
  elseif hint and hint.failed then caption = text("shovey_save_failed")
  elseif hint and hint.status == "thinking" then caption = text("shovey_hint_thinking")
  elseif hint and hint.accepted then
    caption = message(hint)
    if not hint.topics then
      local landscape = game.landscape
      if source.grid then landscape = source.grid.landscape end
      local needed
      for fontSize = 17, 12, -1 do
        size = fontSize
        moves, needed = moveLayout(hint.preview, landscape, caption, width - 40, size)
        if needed <= game.height - 24 then break end
      end
      height = math.max(height, needed)
    end
  end
  local x, y = (game.width - width) / 2, (game.height - height) / 2
  game.targets = {}
  theme.box(0, 0, game.width, game.height, 0x141b1b, nil, nil, 0.55)
  theme.hit(game, 0, 0, game.width, game.height, function() game:back() end, false, "outside-hints")
  theme.box(x, y, width, height, theme.base, theme.border, 14)
  theme.hit(game, x, y, width, height, function() end, false, "hint-panel")
  theme.text(text("shovey_hint"), x + 44, y + 8, width - 88, 38, 22)
  theme.icon(game, x + 6, y + 6, 38, "assets/shovey/controls/back.png", function() game:back() end, true)
  theme.text(caption, x + 20, y + 61, width - 40, 18, size, "left")
  for _, move in ipairs(moves) do
    local left, top = x + 20 + move.x, y + move.y
    moveIcon(left, top, move)
    theme.text(move.label, left + 26, top, move.width, 20, size, "left")
  end
  if source.hintEmpty then
    theme.action(game, x + 20, y + height - 62, width - 40, 44, text("shovey_shop_shop"), function()
      game.shopTab = "hints"
      game:open("shop")
    end, true)
  end
end

return view
