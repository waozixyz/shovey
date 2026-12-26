local frame = require("../shop/shop_frame")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local awards = {}
local art = "assets/shovey/"
local badges = {
  ["shovey.first"] = "shop/profile-96.png",
  ["shovey.ten"] = "collectibles/brass-compass.png",
  ["shovey.fifty"] = "collectibles/golden-feather.png",
  ["shovey.campaign"] = "shop/trophy.png",
  ["shovey.finder"] = "collectibles/glow-crystal.png",
  ["shovey.collection"] = "shop/book.png",
  ["shovey.secret"] = "shop/chest-closed.png",
}

local function badge(row, cx, cy, now)
  theme.color(row.awarded and 0xffb639 or 0x906241)
  love.graphics.circle("fill", cx, cy, 33)
  theme.color(row.awarded and 0x652c80 or 0x372241)
  love.graphics.circle("fill", cx, cy, 30)
  local icon = badges[row.id]
  if icon then
    theme.art(art .. icon, cx - 24, cy - 24, 48, 48)
  elseif row.id == "shovey.perfect" then
    theme.star(cx, cy, 22, true)
  else
    theme.star(cx - 16, cy + 7, 11, true)
    theme.star(cx + 16, cy + 7, 11, true)
    theme.star(cx, cy - 8, 15, true)
  end
  if row.awarded then theme.goldSparkles(cx - 30, cy - 30, 60, 60, now) end
end

function awards.draw(view)
  frame.garden(view)
  local w = math.min(view.width - 20, 568)
  local x, header = (view.width - w) / 2, math.min(94, view.height * 0.15)
  theme.clip(view, x, 0, w, header)
  frame.board(view, x, 0, w, header / 0.19, text("shovey_achievements"))
  theme.unclip(view)
  local rows = view.achievements.rows
  if not rows then return end
  local earned, total, width = 0, 0, w - 104
  local heights, font = {}, theme.font(15)
  for i, row in ipairs(rows) do
    if row.awarded then earned = earned + 1 end
    local _, lines = font:getWrap(row.description, width)
    heights[i] = math.max(106, 76 + #lines * font:getHeight())
    total = total + heights[i] + 8
  end
  local cx = view.width / 2
  theme.art(art .. "shop/trophy.png", cx - 50, header + 4, 34, 34)
  theme.text(earned .. " / " .. #rows, cx - 10, header, 68, 42, 19, "center", 0xffe6a3, true)
  local top = header + 44
  local height = view.height - top
  view.scrollMax = math.max(0, total - height)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, x, top, w, height)
  local y = top - view.scroll
  for i, row in ipairs(rows) do
    local h = heights[i]
    if y + h > top and y < view.height then
      local current = row.awarded and row.target or row.progress
      local left = x + 88
      theme.box(x, y, w, h, row.awarded and 0xffb638 or 0xb57a41, nil, 12)
      theme.box(x + 3, y + 3, w - 6, h - 6, row.awarded and 0xffe39a or 0xffedc6, nil, 10)
      badge(row, x + 44, y + h / 2, view.now)
      theme.text(row.title, left, y + 6, width, 27, 19, "left", 0x602973, true)
      theme.text(row.description, left, y + 35, width, font:getHeight(), 15, "left", 0x432317)
      local bar = width - 74
      theme.box(left, y + h - 26, bar, 12, 0x44273b, nil, 6)
      if current > 0 then
        theme.box(left + 2, y + h - 24, (bar - 4) * current / row.target, 8, row.awarded and 0x8ee850 or 0xffb639, nil, 4)
      end
      theme.text(current .. " / " .. row.target, left + bar, y + h - 34, 74, 28, 15, "right", 0x432317, true)
    end
    y = y + h + 8
  end
  theme.unclip(view)
end

return awards
