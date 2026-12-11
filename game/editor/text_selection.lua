local field = require("./field")
local selection = {}

local function following(text, at)
  at = math.min(#text, at + 1)
  while at < #text do
    local byte = string.byte(text, at + 1)
    if byte < 128 or byte >= 192 then break end
    at = at + 1
  end
  return at
end

function selection.layout(value, font, width)
  if value.font == font and value.width == width and value.lines then return end
  value.font, value.width, value.lines = font, width, {}
  local first, at = 0, 0
  while at < #value.text do
    local nextAt = following(value.text, at)
    if string.sub(value.text, at + 1, nextAt) == "\n" then
      value.lines[#value.lines + 1] = { first = first, last = at }
      first, at = nextAt, nextAt
    elseif at > first and font:getWidth(string.sub(value.text, first + 1, nextAt)) > width then
      value.lines[#value.lines + 1] = { first = first, last = at }
      first = at
    else
      at = nextAt
    end
  end
  value.lines[#value.lines + 1] = { first = first, last = at }
  value.lineHeight = math.ceil(font:getHeight() * 1.2)
end

local function rowAt(value, cursor)
  for index, line in ipairs(value.lines) do if cursor <= line.last then return index end end
  return #value.lines
end

function selection.point(value, x, y, shift)
  if not value.lines then return end
  local row = math.max(1, math.min(#value.lines, math.floor(y / value.lineHeight) + 1))
  local line = value.lines[row]
  local part = field.new(string.sub(value.text, line.first + 1, line.last))
  field.point(part, value.font, x, false)
  value.cursor = line.first + part.cursor
  if not shift then value.anchor = value.cursor end
end

function selection.key(value, key, shift, control, copy)
  if not value.lines then return false end
  if control and key == "c" then
    local text = field.selected(value)
    if text ~= "" then copy(text) end
  elseif control and key == "a" then value.anchor, value.cursor = 0, #value.text
  elseif key == "left" or key == "right" then field.key(value, key, shift)
  elseif key == "home" or key == "end" then
    local line = value.lines[rowAt(value, value.cursor)]
    value.cursor = control and (key == "home" and 0 or #value.text) or (key == "home" and line.first or line.last)
    if not shift then value.anchor = value.cursor end
  elseif key == "up" or key == "down" then
    local row = rowAt(value, value.cursor)
    local line = value.lines[row]
    local x = value.font:getWidth(string.sub(value.text, line.first + 1, value.cursor))
    selection.point(value, x, (row - 1 + (key == "up" and -1 or 1)) * value.lineHeight, shift)
  else return false end
  return true
end

function selection.scroll(value, scroll, height)
  local y = (rowAt(value, value.cursor) - 1) * value.lineHeight
  if y < scroll then return y end
  return math.max(scroll, y + value.lineHeight - height)
end

function selection.draw(value, x, y, height, scroll, theme)
  local first, last = field.selection(value)
  local low = math.max(1, math.floor(scroll / value.lineHeight) + 1)
  local high = math.min(#value.lines, math.ceil((scroll + height) / value.lineHeight) + 1)
  for index = low, high do
    local line = value.lines[index]
    local top = y + (index - 1) * value.lineHeight - scroll
    local left, right = math.max(first, line.first), math.min(last, line.last)
    if right > left or (last > line.last and first <= line.last) then
      local offset = value.font:getWidth(string.sub(value.text, line.first + 1, left))
      local width = value.font:getWidth(string.sub(value.text, left + 1, right)) + (last > line.last and 4 or 0)
      theme.box(x + offset, top, width, value.lineHeight, theme.selected, nil, nil, 0.25)
    end
    theme.color(theme.textColor)
    love.graphics.print(string.sub(value.text, line.first + 1, line.last), x, top)
    if value.cursor >= line.first and value.cursor <= line.last and rowAt(value, value.cursor) == index then
      local caret = value.font:getWidth(string.sub(value.text, line.first + 1, value.cursor))
      theme.box(x + caret, top, 1, value.lineHeight, theme.selected)
    end
  end
end
return selection
