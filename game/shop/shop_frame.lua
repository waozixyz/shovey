local theme = require("../ui/shovey_theme")
local wallet = require("./shop_state")
local frame = {}
local art = "assets/shovey/shop/"
local coins = art .. "coins.png"
local hint = "assets/shovey/controls/hint.png"
local cream = 0xfff3ce

local function balance(path, value, x, width)
  theme.box(x, 12, width, 32, 0x0b0818, nil, 16, 0.9)
  local size = math.min(36, width * 0.38)
  theme.art(path, x, 28 - size / 2, size, size)
  theme.text(tostring(value), x + size, 12, width - size - 4, 32, 17, "center", cream, true)
end

local function gardenImage(view)
  return "assets/player/shovey" .. (view.height > view.width and "-portrait.jpg" or "-landscape.jpg")
end

function frame.garden(view)
  local w, h = view.width, view.height
  theme.art(gardenImage(view), 0, 0, w, h, true)
  theme.box(0, 0, w, h, 0x0e0920, nil, nil, 0.83)
end

-- Repaint part of the garden over a list that scrolls past its edge. Changing
-- the scissor instead makes software displays redraw the whole window.
function frame.gardenStrip(view, y, height)
  local width = view.width
  local image = theme.image(gardenImage(view))
  local imageWidth, imageHeight = image:getDimensions()
  local scale = math.max(width / imageWidth, view.height / imageHeight)
  local left = (imageWidth - width / scale) / 2
  local top = (imageHeight - view.height / scale) / 2 + y / scale
  theme.color(0xffffff)
  love.graphics.draw(image, love.graphics.newQuad(left, top, width / scale, height / scale, imageWidth, imageHeight),
    0, y, 0, scale, scale)
  theme.box(0, y, width, height, 0x0e0920, nil, nil, 0.83)
end

function frame.backdrop(view, dew)
  frame.garden(view)
  local count = dew and 3 or 2
  local span = math.min(118, (view.width - 8) / count - 8)
  local x = (view.width - count * (span + 8) + 8) / 2
  balance(coins, view.coins, x, span)
  balance(hint, wallet.hintBankFor(view.chest), x + span + 8, span)
  if dew then balance(art .. "dew.png", dew, x + (span + 8) * 2, span) end
  if not view.shopConfirm then
    theme.hit(view, x, 6, span, 44, function()
      view.shopTab, view.shopJump = "coins", "coins"
      view:open("shop")
    end, 12, "balance-coins")
    if dew then
      theme.hit(view, x + (span + 8) * 2, 6, span, 44, function() view:open("profile", "buy-dew") end, 12, "balance-dew")
    end
  end
end

function frame.board(view, x, y, w, h, caption)
  local image = theme.image(art .. "missions.png")
  theme.color(0xffffff)
  love.graphics.draw(image, x, y, 0, w / image:getWidth(), h / image:getHeight())
  local cy = y + h * 0.09
  theme.text(caption, x + w * 0.28, cy - 22, w * 0.44, 44, math.min(30, w * 0.063), "center", 0xffffff, true)
  frame.close(view, x + w * 0.875, cy, "assets/shovey/controls/back.png")
end

function frame.close(view, cx, cy, id)
  theme.box(cx - 19, cy - 17, 38, 38, 0x681f24, nil, 8)
  theme.box(cx - 19, cy - 20, 38, 38, 0xbd2836, 0x581d20, 8)
  theme.color(0xfff7e9)
  love.graphics.setLineWidth(5)
  love.graphics.line(cx - 9, cy - 10, cx + 9, cy + 8)
  love.graphics.line(cx + 9, cy - 10, cx - 9, cy + 8)
  love.graphics.setLineWidth(1)
  theme.hit(view, cx - 22, cy - 22, 44, 44, function() view:back() end, 8, id)
end

return frame
