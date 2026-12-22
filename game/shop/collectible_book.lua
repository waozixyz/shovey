local collectibles = require("./collectibles")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local book = {}
local cover = "assets/shovey/shop/book.png"
local columns = 4

local steps = { left = -1, right = 1, up = -columns, down = columns }
function book.key(view, key)
  local step = steps[key]
  if key == "return" or key == "space" then
    if view.journalItem then return end
    step = 1
  end
  if not step then return end
  local count = #collectibles.items
  if not view.journalItem then step = step < 0 and -1 or 1 end
  local index = view.journalItem or (step == 1 and 0 or 1)
  for _ = 1, count do
    index = (index - 1 + step) % count + 1
    if collectibles.found(index) then
      view.journalItem = index
      return
    end
  end
end

local function entry(view, index, x, y, size)
  local item = collectibles.items[index]
  if not collectibles.found(index) then
    theme.box(x, y, size, size, 0xe7d9bb, theme.border, 12)
    theme.text("?", x, y, size, size, math.floor(size * 0.58), "center", 0x6f5a36)
    return
  end
  local selected = view.journalItem == index
  local edge = selected and theme.selected or 0xb99244
  local rim = selected and 3 or 1
  theme.box(x, y, size, size + 2, edge, nil, 12)
  theme.box(x + rim, y + rim, size - rim * 2, size - rim * 2, selected and 0xe3efcf or theme.base, nil, 12 - rim)
  theme.art(item.icon, x + 6, y + 6, size - 12, size - 12)
  theme.hit(view, x, y, size, size, function()
    if collectibles.found(index) then view.journalItem = index end
  end, 12, "journal-" .. item[1])
end

local function detail(item, complete, x, y, w, h, wide)
  local size = math.min(wide and 132 or 92, h - (wide and 112 or 24), w - 32)
  local line = item and text(item.line) or text(complete and "shovey_book_complete" or "shovey_book_hint")
  local align = wide and "center" or "left"
  local width = w - (wide and 24 or size + 36)
  local font = theme.font(15)
  local _, lines = font:getWrap(line, width)
  local lineHeight = font:getHeight()
  local block = #lines * lineHeight + (item and 30 or 0)
  theme.box(x, y, w, h, theme.base, theme.border, 16)
  local top = y + math.floor((h - block - (wide and size + 16 or 0)) / 2)
  local iconX = wide and x + (w - size) / 2 or x + 12
  theme.art(item and item.icon or cover, iconX, wide and top or y + (h - size) / 2, size, size)
  x = x + (wide and 12 or size + 24)
  if wide then top = top + size + 16 end
  if item then
    theme.text(text(item.name), x, top, width, 26, 19, align, theme.selected, true)
    top = top + 30
  end
  theme.text(line, x, top, width, lineHeight, 15, align)
end

function book.draw(view)
  local count, found = #collectibles.items, 0
  for index in ipairs(collectibles.items) do
    if collectibles.found(index) then found = found + 1 end
  end
  if view.journalItem and not collectibles.found(view.journalItem) then view.journalItem = nil end
  theme.header(view, 56, text("shovey_book"), function() view:back() end)
  theme.text(found .. " / " .. count, view.width - 80, 0, 72, 56, 16, "center", theme.selected, true)

  local wide = view.width >= 440 and view.width > view.height
  local gap = view.width < 400 and 8 or 10
  local rows = math.ceil(count / columns)
  local available = view.height - 56
  if available <= 0 then return end
  local panel = wide and math.min(300, math.floor(view.width * 0.39)) or math.max(100, math.min(140, math.floor(view.height * 0.2)))
  local width = view.width - 24 - (wide and panel + 16 or 0)
  local height = available - 24 - (wide and 0 or panel + 16)
  local side = math.max(44, math.floor(math.min(112, (width + gap) / columns - gap, (height + gap) / rows - gap)))
  local gridW, gridH = columns * (side + gap) - gap, rows * (side + gap) - gap
  local content = gridH + (wide and 0 or panel + 16) + 24
  view.scrollMax = math.max(0, content - available)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, 0, 56, view.width, available)
  local left = 12 + math.floor((width - gridW) / 2)
  local top = 68 + math.floor(math.max(0, available - content) / 2) - view.scroll
  for index in ipairs(collectibles.items) do
    local x = left + (index - 1) % columns * (side + gap)
    local y = top + math.floor((index - 1) / columns) * (side + gap)
    entry(view, index, x, y, side)
  end
  local item = collectibles.items[view.journalItem]
  if wide then
    detail(item, found == count, left + gridW + 16, top, panel, gridH, true)
  else
    detail(item, found == count, left, top + gridH + 16, gridW, panel, false)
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
