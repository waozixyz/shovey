local field = require("./field")
local theme = require("../ui/shovey_theme")
local widget = {}
function widget.draw(view, value, x, y, width, height, hint, focused, focus)
  theme.box(x, y, width, height, theme.base, focused and theme.selected or theme.border, 8)
  local font = theme.font(16)
  local caret, first, last = field.layout(value, font, width - 20)
  theme.clip(view, x + 8, y + 2, width - 16, height - 4)
  if focused and first ~= last then theme.box(x + 10 + first, y + 6, last - first, height - 12, theme.selected, nil, nil, 0.25) end
  love.graphics.setFont(font); theme.color(theme.textColor)
  local text = value.text ~= "" and value.text or hint
  love.graphics.print(text, x + 10 - value.scroll, y + (height - font:getHeight()) / 2)
  if focused then theme.box(x + 10 + caret, y + 7, 1, height - 14, theme.selected) end
  theme.unclip(view)
  local function point(px, extend)
    field.point(value, font, px - x - 10, extend)
  end
  local count = #view.targets
  theme.hit(view, x, y, width, height, function() end, 8, hint)
  local target = #view.targets > count and view.targets[#view.targets]
  if target then
    target.press = function(px)
      focus()
      point(px, love.keyboard.isDown("lshift", "rshift"))
    end
    target.drag = function(px) point(px, true) end
  end
end
function widget.key(value, key)
  return field.key(value, key, love.keyboard.isDown("lshift", "rshift"), love.keyboard.isDown("lctrl", "rctrl", "lgui", "rgui"),
    { read = love.system.getClipboardText, write = love.system.setClipboardText })
end
return widget
