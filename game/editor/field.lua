-- Byte offsets keep persisted names intact, including old malformed bytes.
-- New text must be valid UTF-8 and fit as a whole before it replaces a selection.
local field = {}

local function continuation(byte)
  return byte and byte >= 128 and byte < 192
end

local function previous(text, at)
  at = math.max(0, at - 1)
  while at > 0 and continuation(string.byte(text, at + 1)) do at = at - 1 end
  return at
end

local function following(text, at)
  at = math.min(#text, at + 1)
  while at < #text and continuation(string.byte(text, at + 1)) do at = at + 1 end
  return at
end

function field.valid(text)
  local at = 1
  while at <= #text do
    local byte = string.byte(text, at)
    if byte < 32 or byte == 127 then return false end
    local size = byte < 128 and 1 or byte >= 194 and byte <= 223 and 2 or
      byte >= 224 and byte <= 239 and 3 or byte >= 240 and byte <= 244 and 4 or 0
    if size == 0 or at + size - 1 > #text then return false end
    for step = 1, size - 1 do
      if not continuation(string.byte(text, at + step)) then return false end
    end
    local second = string.byte(text, at + 1)
    if (byte == 224 and second < 160) or (byte == 237 and second >= 160) or
      (byte == 240 and second < 144) or (byte == 244 and second >= 144) then return false end
    at = at + size
  end
  return true
end

function field.new(text, limit)
  return { text = text or "", cursor = #(text or ""), anchor = #(text or ""), limit = limit or 64, scroll = 0 }
end

function field.selection(value)
  return math.min(value.cursor, value.anchor), math.max(value.cursor, value.anchor)
end

function field.selected(value)
  local first, last = field.selection(value)
  return string.sub(value.text, first + 1, last)
end

function field.insert(value, text)
  if not field.valid(text) then return false end
  local first, last = field.selection(value)
  if #value.text - (last - first) + #text > value.limit then return false end
  value.text = string.sub(value.text, 1, first) .. text .. string.sub(value.text, last + 1)
  value.cursor, value.anchor = first + #text, first + #text
  return true
end

function field.key(value, key, shift, control, clipboard)
  local first, last = field.selection(value)
  if control and key == "a" then
    value.anchor, value.cursor = 0, #value.text
  elseif control and (key == "c" or key == "x") then
    if first ~= last and clipboard then clipboard.write(field.selected(value)) end
    if key == "x" and first ~= last then field.insert(value, "") end
  elseif control and key == "v" then
    if clipboard then field.insert(value, clipboard.read() or "") end
  elseif key == "backspace" or key == "delete" then
    if first == last then
      if key == "backspace" then value.anchor = previous(value.text, first)
      else value.cursor = following(value.text, last) end
    end
    field.insert(value, "")
  elseif key == "left" or key == "right" or key == "home" or key == "end" then
    local cursor
    if key == "home" then cursor = 0
    elseif key == "end" then cursor = #value.text
    elseif not shift and first ~= last then cursor = key == "left" and first or last
    else cursor = key == "left" and previous(value.text, value.cursor) or following(value.text, value.cursor) end
    value.cursor = cursor
    if not shift then value.anchor = cursor end
  elseif key == "return" or key == "kpenter" then
    return "commit"
  elseif key == "escape" then
    return "blur"
  end
  return "handled"
end

-- The caret and selection share the exact font measurement used to draw text.
function field.layout(value, font, width)
  local cursor = font:getWidth(string.sub(value.text, 1, value.cursor))
  value.scroll = math.max(0, math.min(value.scroll, cursor))
  if cursor - value.scroll > width - 4 then value.scroll = cursor - width + 4 end
  local first, last = field.selection(value)
  return cursor - value.scroll, font:getWidth(string.sub(value.text, 1, first)) - value.scroll,
    font:getWidth(string.sub(value.text, 1, last)) - value.scroll
end

function field.point(value, font, x, shift)
  local target, at = x + value.scroll, 0
  while at < #value.text do
    local nextAt = following(value.text, at)
    if (font:getWidth(string.sub(value.text, 1, at)) + font:getWidth(string.sub(value.text, 1, nextAt))) / 2 >= target then break end
    at = nextAt
  end
  value.cursor = at
  if not shift then value.anchor = at end
end

return field
