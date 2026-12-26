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

function frame.garden(view)
  local w, h = view.width, view.height
  theme.art("assets/player/shovey" .. (h > w and "-portrait.jpg" or "-landscape.jpg"), 0, 0, w, h, true)
  theme.box(0, 0, w, h, 0x0e0920, nil, nil, 0.83)
end

function frame.backdrop(view, signedIn, dew)
  frame.garden(view)
  local w = view.width
  local right = w - (signedIn and 52 or 4)
  local profileX = 8
  local span = math.min(118, dew and (right - 84) / 3 or (right - 76) / 2)
  balance(coins, view.coins, 60, span)
  balance(hint, wallet.hintBank(), 68 + span, span)
  if dew then balance(art .. "dew.png", dew, 76 + span * 2, span) end
  theme.icon(view, profileX, 6, 44, art .. "profile.png", function() view:open("profile") end, true)
  if signedIn then
    theme.icon(view, w - 52, 6, 44, art .. "trophy.png", function() view:open("profile", "leaderboard") end, true)
  end
end

function frame.board(view, x, y, w, h, caption)
  local image = theme.image(art .. "missions.png")
  theme.color(0xffffff)
  love.graphics.draw(image, x, y, 0, w / image:getWidth(), h / image:getHeight())
  local cy = y + h * 0.09
  theme.text(caption, x + w * 0.28, cy - 22, w * 0.44, 44, math.min(30, w * 0.063), "center", 0xffffff, true)
  local cx = x + w * 0.875
  theme.box(cx - 19, cy - 17, 38, 38, 0x681f24, nil, 8)
  theme.box(cx - 19, cy - 20, 38, 38, 0xdb3842, 0x581d20, 8)
  theme.color(0xfff7e9)
  love.graphics.setLineWidth(5)
  love.graphics.line(cx - 9, cy - 10, cx + 9, cy + 8)
  love.graphics.line(cx + 9, cy - 10, cx - 9, cy + 8)
  love.graphics.setLineWidth(1)
  theme.hit(view, cx - 22, cy - 22, 44, 44, function() view:back() end, 8, "assets/shovey/controls/back.png")
end

return frame
