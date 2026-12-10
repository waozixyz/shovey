local collectibles = require("./collectibles")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local book = {}
local cover = "assets/shovey/shop/book.png"

function book.draw(view)
  local width = math.min(view.width - 24, 900)
  local left = (view.width - width) / 2
  local found = 0
  for index in ipairs(collectibles.items) do
    if collectibles.found(index) then
      found = found + 1
    end
  end
  local count = #collectibles.items
  theme.header(view, 56, text("shovey_book"), function() view:back() end)
  theme.art(cover, left, 62, 64, 64)
  theme.text(found .. " / " .. count, left + 76, 62, width - 76, 30, 20, "left")
  theme.text(text(found == count and "shovey_book_complete" or "shovey_book_hint"),
    left + 76, 94, width - 76, 32, 14, "left")
  local top, height = 138, view.height - 146
  if height <= 0 then
    return
  end
  local inner = width - 16
  local columns = inner >= 740 and 4 or (inner >= 490 and 3 or 2)
  local gap = 12
  local cardWidth = (inner - gap * (columns - 1)) / columns
  local picture = math.min(cardWidth - 24, 96)
  local cardHeight = picture + 104
  view.scrollMax = math.max(0, math.ceil(count / columns) * (cardHeight + gap) - height)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, left, top, width, height)
  for index, item in ipairs(collectibles.items) do
    local x = left + (index - 1) % columns * (cardWidth + gap)
    local y = top + math.floor((index - 1) / columns) * (cardHeight + gap) - view.scroll
    if y + cardHeight >= top and y < top + height then
      local earned = collectibles.found(index)
      theme.box(x, y, cardWidth, cardHeight, earned and theme.base or 0xebe0c9,
        earned and 0xc7921c or theme.border, 12)
      theme.art(item.icon, x + (cardWidth - picture) / 2, y + 8, picture, picture,
        false, earned and 0xffffff or 0x1c2230)
      if earned then
        theme.text(text(item.name), x + 8, y + picture + 10, cardWidth - 16, 28, 15)
        theme.text(text(item.line), x + 8, y + picture + 38, cardWidth - 16, 60, 13)
      end
    end
  end
  theme.unclip(view)
end

function book.toast(view)
  local item = collectibles.items[view.collectible]
  local age = view.now - (view.collectibleAt or 0)
  if not item or age < 0 or age >= 2.6 then
    return
  end
  local width = math.min(view.width - 32, 380)
  local x = (view.width - width) / 2
  local y = 60 - math.max(0, (0.25 - age) * 48)
  theme.box(x, y, width, 60, theme.base, theme.selected, 14)
  theme.art(item.icon, x + 8, y + 6, 48, 48)
  theme.text(text("shovey_book_found") .. "\n" .. text(item.name), x + 64, y - 8, width - 72, 60, 15, "left")
end

return book
