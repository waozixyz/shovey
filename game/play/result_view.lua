local theme = require("../ui/shovey_theme")
local locales = require("../i18n/locales")
local text = locales.text
local board = require("./shovey_board")
local result = {}

local function sparkle(x, y, size)
  theme.color(0xd4a342, 0.65)
  love.graphics.polygon("fill", x, y - size, x + size * 0.22, y, x, y + size)
  love.graphics.polygon("fill", x - size, y, x, y - size * 0.22, x + size, y)
  love.graphics.polygon("fill", x - size, y, x, y + size * 0.22, x + size, y)
end

local function paintStars(width, compact, starY, stars, elapsed, first, last)
  local spacing = compact and 66 or 80
  for index = first, last do
    local settle = math.min(1, math.max(0, (elapsed - (index - 1) * 0.08) / 0.3))
    local pop = 1 - (1 - settle) ^ 3
    local radius = (compact and 25 or 32) * (index == 2 and 1.2 or 1)
    theme.star(width / 2 + (index - 2) * spacing, starY + (index == 2 and -6 or 4),
      radius * (0.7 + 0.3 * pop), index <= stars)
  end
end

local function paint(view, score, stars, elapsed, last)
  local width, height = view.width, view.height
  local compact = height < 540
  local reward = view.reward and view.reward > 0
  local panelWidth = math.min(400, width - 32)
  local panelHeight = compact and (reward and 320 or 286) or (reward and 410 or 374)
  local x, y = (width - panelWidth) / 2, math.max(16, (height - panelHeight) / 2)
  local caption = string.gsub(text("shovey_result_complete"), "%%", tostring(view.game.level))
  theme.box(x, y + 8, panelWidth, panelHeight, 0x6f7653, nil, 28, 0.1)
  theme.box(x, y, panelWidth, panelHeight, 0xfffbef, 0xe4dac2, 28)
  theme.icon(view, 16, 16, 44, "assets/shovey/controls/levels.png", function() view:open("levels") end, true)
  theme.text(caption, x + 20, y + (compact and 12 or 24), panelWidth - 40, 38,
    compact and 22 or 26, "center", theme.textColor, true)

  local starY = y + (compact and 85 or 126)
  local spacing = compact and 66 or 80
  theme.color(0xf6e6ae, 0.35)
  love.graphics.ellipse("fill", width / 2, starY + 2, spacing * 1.62, compact and 38 or 50)
  if last > 0 then paintStars(width, compact, starY, stars, elapsed, 1, last) end
  sparkle(width / 2 - spacing * 1.45, starY - 22, 6)
  sparkle(width / 2 + spacing * 1.43, starY + 16, 4)

  theme.text(text("shovey_result_score"), x + 24, y + (compact and 126 or 182),
    panelWidth - 48, 22, compact and 13 or 15, "center", 0x6b745f)
  theme.text(tostring(score), x + 24, y + (compact and 146 or 204),
    panelWidth - 48, compact and 42 or 56, compact and 36 or 48)
  theme.text("/ 1000", x + 24, y + (compact and 188 or 260),
    panelWidth - 48, 20, 14, "center", 0x6b745f)
  if reward then
    local rewardY = y + (compact and 212 or 291)
    theme.box(width / 2 - 49, rewardY, 98, 30, 0xf5e8bd, nil, 15)
    theme.art("assets/shovey/shop/coins.png", width / 2 - 34, rewardY + 3, 24, 24)
    theme.text(text("shovey_completion_coins"), width / 2 - 5, rewardY, 44, 30, 17, "left")
  end

  local buttonX, buttonY = x + 24, y + panelHeight - (compact and 64 or 78)
  local buttonWidth, buttonHeight = panelWidth - 48, compact and 46 or 54
  local label = text("shovey_next")
  theme.box(buttonX, buttonY + 4, buttonWidth, buttonHeight, 0x234b35, nil, 16)
  theme.box(buttonX, buttonY, buttonWidth, buttonHeight, 0x477951, nil, 16)
  theme.text(label, buttonX + 20, buttonY, buttonWidth - 56, buttonHeight, 20,
    "center", theme.selectedText, true)
  local arrowX, arrowY = buttonX + buttonWidth - 27, buttonY + buttonHeight / 2
  theme.color(theme.selectedText)
  love.graphics.setLineWidth(2)
  love.graphics.line(arrowX - 4, arrowY - 5, arrowX + 1, arrowY, arrowX - 4, arrowY + 5)
  love.graphics.setLineWidth(1)
  theme.hit(view, buttonX, buttonY, buttonWidth, buttonHeight, function() view:resume() end, 16, label)
  return starY, x, y, panelWidth, panelHeight
end

-- The standalone host already clears to theme.background. Keep a small
-- border for the outline and shadow, plus the separate Levels button.
local function regions(frame, saved, x, y, width, height)
  if width < 280 or height + 16 >= frame.height then return end
  local left, top = math.floor(x) - 4, math.floor(y) - 4
  local w, h = math.ceil(x + width) + 4 - left, math.ceil(y + height) + 12 - top
  if left < 0 or top < 0 or left + w > frame.width or top + h > frame.height then return end
  saved.x, saved.y = left, top
  saved.panel = board.canvasRegion(frame.image, left, top, w, h)
  saved.levels = board.canvasRegion(frame.image, 12, 12, 52, 56)
end

-- Reuse the board margins for the static card. Only the stars move.
-- Add each star to the same canvas as soon as it reaches its final size.
local function drawResult(view)
  if view.resultGame ~= view.game then
    view.resultGame, view.resultAt, view.resultStarts = view.game, view.now, view.web
  elseif view.resultStarts then
    -- The first picture is a full cover and takes a browser longer. Count from its end.
    view.resultAt, view.resultStarts = view.now, nil
  end
  local elapsed = math.max(0, view.now - view.resultAt)

  local score, stars = view:score()
  local frame = view.boardFrame
  if not frame or view.clip or frame.width ~= view.width or frame.height ~= view.height then
    return paint(view, score, stars, elapsed, 3)
  end
  local target = love.graphics.getCanvas()
  local dpi = target and target:getDPIScale() or love.graphics.getDPIScale()
  if frame.dpi ~= dpi then return paint(view, score, stars, elapsed, 3) end
  local settled = elapsed >= 0.46 and 3 or elapsed >= 0.38 and 2 or elapsed >= 0.30 and 1 or 0
  local saved, language = frame.result, locales.code()
  if saved and saved.level == view.game.level and saved.score == score and saved.stars == stars and
    settled >= saved.settled and saved.reward == view.reward and saved.language == language then
    if settled > saved.settled then
      frame.image:renderTo(function()
        paintStars(view.width, view.height < 540, saved.starY, stars, elapsed, saved.settled + 1, settled)
      end)
      saved.settled = settled
    end
    for _, button in ipairs(saved.buttons) do view.targets[#view.targets + 1] = button end
  else
    local first = #view.targets + 1
    local starY, x, y, width, height
    frame.image:renderTo(function()
      local fill = theme.background
      love.graphics.clear(math.floor(fill / 65536) / 255, math.floor(fill / 256) % 256 / 255, fill % 256 / 255, 1)
      starY, x, y, width, height = paint(view, score, stars, elapsed, settled)
    end)
    local buttons = {}
    for i = first, #view.targets do buttons[#buttons + 1] = view.targets[i] end
    frame.result = { level = view.game.level, score = score, stars = stars, reward = view.reward,
      language = language, buttons = buttons, starY = starY, settled = settled }
    regions(frame, frame.result, x, y, width, height)
  end
  love.graphics.setColor(1, 1, 1, 1)
  local card = frame.result
  if card.panel then
    love.graphics.draw(frame.image, card.panel, card.x, card.y)
    love.graphics.draw(frame.image, card.levels, 12, 12)
  else love.graphics.draw(frame.image, 0, 0) end
  if settled < 3 then paintStars(view.width, view.height < 540, frame.result.starY, stars, elapsed, settled + 1, 3) end
end

function result.draw(view)
  drawResult(view)
  -- The board has faded into the page. The card comes out of it the same way.
  local elapsed = view.now - view.resultAt
  if elapsed < 0.2 then
    theme.box(0, 0, view.width, view.height, theme.background, nil, nil, 1 - math.max(0, elapsed) / 0.2)
  end
end

return result
