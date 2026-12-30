local theme = require("../ui/shovey_theme")
local locales = require("../i18n/locales")
local text = locales.text
local result = {}

-- Seconds after the result opens. The card rises in, its stars drop into their
-- places one after another while the score counts up, then the coins follow.
local RISE, STAR_AT, STAR_EVERY, STAR_TIME = 0.34, 0.24, 0.17, 0.32
local GLINT_TIME, COUNT_AT, COUNT_END, COINS_AT, COINS_TIME = 0.4, 0.26, 0.86, 0.72, 0.3
result.DONE = 1.12
local MARGIN = 4

local function share(elapsed, from, seconds)
  return math.max(0, math.min(1, (elapsed - from) / seconds))
end

local function easeOut(t) return 1 - (1 - t) ^ 3 end

-- Goes a little past its end and settles back.
local function land(t)
  local back = t - 1
  return 1 + 2.4 * back ^ 3 + 1.4 * back ^ 2
end

local function sparkle(x, y, size)
  love.graphics.polygon("fill", x, y - size, x + size * 0.22, y, x, y + size)
  love.graphics.polygon("fill", x - size, y, x, y - size * 0.22, x + size, y)
  love.graphics.polygon("fill", x - size, y, x, y + size * 0.22, x + size, y)
end

local function layout(view, reward)
  local width, height = view.width, view.height
  local compact = height < 540
  local w = math.min(400, width - 32)
  local h = compact and (reward and 320 or 286) or (reward and 410 or 374)
  local x, y = math.floor((width - w) / 2), math.floor(math.max(16, (height - h) / 2))
  return { x = x, y = y, w = w, h = h, compact = compact, reward = reward, middle = x + w / 2,
    starY = y + (compact and 85 or 126), spacing = compact and 66 or 80, radius = compact and 25 or 32 }
end

local function rewarded(view) return view.reward ~= nil and view.reward > 0 end

local function starAt(at, index)
  return at.middle + (index - 2) * at.spacing, at.starY + (index == 2 and -6 or 4), at.radius * (index == 2 and 1.2 or 1)
end

-- Puts a star down from its picture. Without one it is drawn point by point.
local function drawStar(pieces, at, index, earned)
  local x, y, radius = starAt(at, index)
  if not pieces then theme.star(x, y, radius, earned); return end
  love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.setColor(1, 1, 1, 1)
  local scale, center = radius / pieces.starRadius, pieces.starCenter
  love.graphics.draw(earned and pieces.star or pieces.socket, x, y, 0, scale, scale, center, center)
  love.graphics.setBlendMode("alpha")
end

-- ALPHA fades the counting score in with its card.
local function drawScore(at, score, alpha)
  local x, y, width = at.x + 24, at.y + (at.compact and 146 or 204), at.w - 48
  local height, size = at.compact and 42 or 56, at.compact and 36 or 48
  if not alpha then theme.text(tostring(score), x, y, width, height, size); return end
  local font = theme.font(size)
  love.graphics.setFont(font)
  theme.color(theme.textColor, alpha)
  love.graphics.printf(tostring(score), x, y + (height - font:getHeight()) / 2, width, "center")
end

local function drawCoins(x, y)
  theme.box(x, y, 98, 30, 0xf5e8bd, nil, 15)
  theme.art("assets/shovey/shop/coins.png", x + 15, y + 3, 24, 24)
  theme.text(text("shovey_completion_coins"), x + 44, y, 44, 30, 17, "left")
end

local function coinsAt(at) return at.middle - 49, at.y + (at.compact and 212 or 291) end

-- What every card has, in parts that each fit into one frame.
local paint = {
  function(_, at, pieces)
    local x, y, w = at.x, at.y, at.w
    theme.box(x, y + 8, w, at.h, 0x6f7653, nil, 28, 0.1)
    theme.box(x, y, w, at.h, 0xfffbef, 0xe4dac2, 28)
    theme.color(0xf6e6ae, 0.35)
    love.graphics.ellipse("fill", at.middle, at.starY + 2, at.spacing * 1.62, at.compact and 38 or 50)
    for index = 1, 3 do drawStar(pieces, at, index, false) end
    theme.color(0xd4a342, 0.65)
    sparkle(at.middle - at.spacing * 1.45, at.starY - 22, 6)
    sparkle(at.middle + at.spacing * 1.43, at.starY + 16, 4)
  end,
  function(_, at)
    theme.text(text("shovey_result_score"), at.x + 24, at.y + (at.compact and 126 or 182),
      at.w - 48, 22, at.compact and 13 or 15, "center", 0x6b745f)
    theme.text("/ 1000", at.x + 24, at.y + (at.compact and 188 or 260), at.w - 48, 20, 14, "center", 0x6b745f)
  end,
  function(view, at)
    local label = text("shovey_next")
    local x, y = at.x + 24, at.y + at.h - (at.compact and 64 or 78)
    local w, h = at.w - 48, at.compact and 46 or 54
    theme.box(x, y + 4, w, h, 0x234b35, nil, 16)
    theme.box(x, y, w, h, 0x477951, nil, 16)
    theme.text(label, x + 20, y, w - 56, h, 20, "center", theme.selectedText, true)
    local arrowX, arrowY = x + w - 27, y + h / 2
    theme.color(theme.selectedText)
    love.graphics.setLineWidth(2)
    love.graphics.line(arrowX - 4, arrowY - 5, arrowX + 1, arrowY, arrowX - 4, arrowY + 5)
    love.graphics.setLineWidth(1)
    theme.hit(view, x, y, w, h, function() view:resume() end, 16, label)
  end,
}

local function drawCaption(at, level)
  local caption = string.gsub(text("shovey_result_complete"), "%%", tostring(level))
  theme.text(caption, at.x + 20, at.y + (at.compact and 12 or 24), at.w - 40, 38,
    at.compact and 22 or 26, "center", theme.textColor, true)
end

local function paintLevels(view)
  theme.icon(view, 16, 16, 44, "assets/shovey/controls/levels.png", function() view:open("levels") end, true)
end

local function paintResults(at, score, stars, pieces)
  for index = 1, stars do drawStar(pieces, at, index, true) end
  drawScore(at, score)
  if at.reward then drawCoins(coinsAt(at)) end
end

local function clearPage()
  local fill = theme.background
  love.graphics.clear(math.floor(fill / 65536) / 255, math.floor(fill / 256) % 256 / 255, fill % 256 / 255, 1)
end

local function onCard(image, at, draw, ...)
  local values = { ... }
  image:renderTo(function()
    love.graphics.push()
    love.graphics.translate(MARGIN - at.x, MARGIN - at.y)
    draw(unpack(values))
    love.graphics.pop()
  end)
end

-- The moving pieces are drawn from pictures, each with a clear border for smooth edges.
local function piece(width, height, draw)
  local image = theme.picture(width, height, draw)
  image:setFilter("linear", "linear")
  return image
end

local function starPiece(pieces, earned)
  local center = pieces.starCenter
  return piece(center * 2, center * 2, function() theme.star(center, center, pieces.starRadius, earned) end)
end

local function newCard(at) return love.graphics.newCanvas(at.w + 2 * MARGIN, at.h + 16) end

-- Paints with a hit list of its own and answers it.
local function hits(view, draw)
  local targets, clip = view.targets, view.clip
  view.targets, view.clip = {}, nil
  draw()
  local own = view.targets
  view.targets, view.clip = targets, clip
  return own
end

-- What all results share: painted once, in parts, for the size and language of the window.
local parts = {
  function(_, pieces)
    pieces.starRadius = pieces.at.radius * 1.2
    pieces.starCenter = math.ceil(pieces.starRadius) + 3
    pieces.socket = starPiece(pieces, false)
  end,
  function(_, pieces) pieces.star = starPiece(pieces, true) end,
  function(_, pieces)
    pieces.glint = piece(18, 18, function() theme.color(0xe9b23c); sparkle(9, 9, 7) end)
    pieces.coins = piece(98, 30, function() drawCoins(0, 0) end)
  end,
  function(view, pieces)
    pieces.buttons = hits(view, function()
      pieces.levels = theme.picture(76, 80, function() clearPage(); paintLevels(view) end)
    end)
  end,
  function(_, pieces)
    -- The digits that the score counts through are ready before the first of them shows.
    local at = pieces.at
    theme.picture(at.w, 60, function() drawScore({ x = 0, y = at.compact and -146 or -204, w = at.w, compact = at.compact }, "0123456789") end)
  end,
}
for _, reward in ipairs({ false, true }) do
  for index, draw in ipairs(paint) do
    parts[#parts + 1] = function(view, pieces)
      local blank = pieces.blanks[reward]
      if index == 1 then
        blank = { at = layout(view, reward) }
        blank.image = newCard(blank.at)
        blank.image:renderTo(clearPage)
        pieces.blanks[reward] = blank
      end
      local targets = hits(view, function() onCard(blank.image, blank.at, draw, view, blank.at, pieces) end)
      if #targets > 0 then blank.buttons = targets end
    end
  end
end

local function piecesOf(view)
  local pieces, language, dpi = view.resultPieces, locales.code(), love.graphics.getDPIScale()
  if not pieces or pieces.width ~= view.width or pieces.height ~= view.height or pieces.language ~= language or
    pieces.dpi ~= dpi then
    pieces = { width = view.width, height = view.height, language = language, dpi = dpi, part = 0,
      at = layout(view, false), blanks = {} }
    view.resultPieces = pieces
  end
  return pieces
end

-- Paints what all results share, one part per call. Answers whether nothing was left to paint.
function result.prepareShared(view)
  if not love.graphics.newCanvas then return true end
  local pieces = piecesOf(view)
  if pieces.part == #parts then return true end
  pieces.part = pieces.part + 1
  parts[pieces.part](view, pieces)
  return false
end

local function isCurrent(view, card, score, stars)
  return card and card.game == view.game and card.score == score and card.stars == stars and
    card.reward == rewarded(view) and card.pieces == piecesOf(view)
end

-- Paints the card of this win ahead, one part per frame. Answers whether nothing was left to paint.
function result.prepare(view)
  if not result.prepareShared(view) then return false end
  if not love.graphics.newCanvas then return true end
  local score, stars = view:score()
  local card = view.resultCard
  if isCurrent(view, card, score, stars) then return true end
  local pieces, reward = piecesOf(view), rewarded(view)
  local blank = pieces.blanks[reward]
  local at = blank.at
  local image = card and card.pieces == pieces and card.reward == reward and card.image or newCard(at)
  onCard(image, at, function()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(blank.image, at.x - MARGIN, at.y - MARGIN)
    drawCaption(at, view.game.level)
  end)
  view.resultCard = { game = view.game, score = score, stars = stars, reward = reward, pieces = pieces, at = at, image = image,
    buttons = { blank.buttons[1], pieces.buttons[1] } }
  return false
end

local function drawPiece(image, x, y, size, scale, angle, alpha)
  -- The picture holds colors already multiplied by their own cover.
  love.graphics.setColor(alpha, alpha, alpha, alpha)
  love.graphics.draw(image, x, y, angle, scale, scale, size / 2, size / 2)
end

local function drawStars(card, elapsed)
  local at, pieces = card.at, card.pieces
  love.graphics.setBlendMode("alpha", "premultiplied")
  for index = 1, card.stars do
    local from = STAR_AT + (index - 1) * STAR_EVERY
    local t = share(elapsed, from, STAR_TIME)
    if t > 0 then
      local x, y, radius = starAt(at, index)
      local size = land(t)
      drawPiece(pieces.star, x, y - 18 * (1 - easeOut(t)), pieces.starCenter * 2, radius / pieces.starRadius * size,
        -0.5 * (1 - easeOut(t)), math.min(1, t * 4))
      local glint = share(elapsed, from + STAR_TIME * 0.45, GLINT_TIME)
      if glint > 0 and glint < 1 then
        local away = radius * (0.8 + 0.75 * easeOut(glint))
        for ray = 0, 5 do
          local angle = (ray + 0.5) * math.pi / 3
          drawPiece(pieces.glint, x + math.cos(angle) * away, y + math.sin(angle) * away, 18,
            1.1 * (1 - glint), 0, 1 - glint)
        end
      end
    end
  end
  if card.reward then
    local t = share(elapsed, COINS_AT, COINS_TIME)
    if t > 0 then
      local x, y = coinsAt(at)
      local size, alpha = land(t), math.min(1, t * 4)
      love.graphics.setColor(alpha, alpha, alpha, alpha)
      love.graphics.draw(pieces.coins, x + 49, y + 15, 0, size, size, 49, 15)
    end
  end
  love.graphics.setBlendMode("alpha")
end

function result.draw(view)
  if not love.graphics.newCanvas then
    local at, score, stars = layout(view, rewarded(view)), view:score()
    view.resultGame, view.resultAt = view.game, view.now
    paintLevels(view)
    for _, draw in ipairs(paint) do draw(view, at) end
    drawCaption(at, view.game.level)
    paintResults(at, score, stars)
    return
  end
  while not result.prepare(view) do end
  local card = view.resultCard
  if view.resultGame ~= view.game then
    view.resultGame, view.resultAt, view.resultStarts = view.game, view.now, view.web
  elseif view.resultStarts then
    -- The first picture can take a browser longer. Count from its end.
    view.resultAt, view.resultStarts = view.now, nil
  end
  local elapsed = math.max(0, view.now - view.resultAt)
  local at = card.at
  if elapsed >= result.DONE and not card.settled then
    card.settled = true
    onCard(card.image, at, paintResults, at, card.score, card.stars, card.pieces)
  end
  for _, button in ipairs(card.buttons) do view.targets[#view.targets + 1] = button end
  -- The board has faded into the page. The card rises out of it.
  local rise = card.settled and 1 or easeOut(share(elapsed, 0, RISE))
  local dpi = card.pieces.dpi
  local lift = math.floor(26 * (1 - rise) * dpi + 0.5) / dpi
  love.graphics.setColor(1, 1, 1, rise)
  love.graphics.draw(card.pieces.levels, 0, 0)
  love.graphics.draw(card.image, at.x - MARGIN, at.y - MARGIN + lift)
  if card.settled then love.graphics.setColor(1, 1, 1, 1); return end
  love.graphics.push()
  love.graphics.translate(0, lift)
  drawStars(card, elapsed)
  drawScore(at, math.floor(card.score * easeOut(share(elapsed, COUNT_AT, COUNT_END - COUNT_AT)) + 0.5), rise)
  love.graphics.pop()
  love.graphics.setColor(1, 1, 1, 1)
end

return result
