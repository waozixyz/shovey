local theme = {
  background = 0xf5ecd9, base = 0xfff7e5, text = 0x283b2c,
  selected = 0x3e6e46, selectedText = 0xfff8e9, border = 0xc7b692,
  danger = 0xad3932, warning = 0xb77716,
}
local images, fonts = {}, {}

function theme.color(rgb, alpha)
  love.graphics.setColor(math.floor(rgb / 65536) / 255,
    math.floor(rgb / 256) % 256 / 255, rgb % 256 / 255, alpha or 1)
end

function theme.box(x, y, width, height, fill, border, radius, alpha)
  theme.color(fill, alpha)
  if radius then
    love.graphics.rectangle("fill", x, y, width, height, radius, radius)
  else
    love.graphics.rectangle("fill", x, y, width, height)
  end
  if border then
    theme.color(border)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, width - 1, height - 1, radius or 0, radius or 0)
  end
end

function theme.font(size)
  if not fonts[size] then
    fonts[size] = love.graphics.newFont(size)
  end
  return fonts[size]
end

function theme.text(text, x, y, width, height, size, align, color, fit)
  if not text or text == "" or width <= 0 or height <= 0 then
    return
  end
  local font = theme.font(size)
  if fit then
    while size > 12 and font:getWidth(text) > width do
      size = size - 1
      font = theme.font(size)
    end
  end
  love.graphics.setFont(font)
  theme.color(color or theme.textColor or 0x283b2c)
  love.graphics.printf(text, x, y + (height - font:getHeight()) / 2, width, align or "center")
end

function theme.image(path)
  if not images[path] then
    local image = love.graphics.newImage(path)
    image:setFilter("linear", "linear")
    images[path] = image
  end
  return images[path]
end

function theme.art(path, x, y, width, height, cover, tint)
  local image = theme.image(path)
  local imageWidth, imageHeight = image:getWidth(), image:getHeight()
  local scale = cover and math.max(width / imageWidth, height / imageHeight) or
    math.min(width / imageWidth, height / imageHeight)
  theme.color(tint or 0xffffff)
  love.graphics.draw(image, x + (width - imageWidth * scale) / 2,
    y + (height - imageHeight * scale) / 2, 0, scale, scale)
end

function theme.hit(view, x, y, width, height, action)
  local clip = view.clip
  if clip then
    local right = math.min(x + width, clip.x + clip.width)
    local bottom = math.min(y + height, clip.y + clip.height)
    x, y = math.max(x, clip.x), math.max(y, clip.y)
    width, height = right - x, bottom - y
  end
  if width > 0 and height > 0 then
    view.targets[#view.targets + 1] = { x = x, y = y, width = width, height = height, action = action }
  end
end

function theme.targetAt(view, x, y)
  for index = #view.targets, 1, -1 do
    local target = view.targets[index]
    if x >= target.x and x < target.x + target.width and y >= target.y and y < target.y + target.height then
      return target
    end
  end
end

function theme.action(view, x, y, width, height, label, callback, primary)
  theme.box(x - 2, y + 2, width + 4, height + 4, primary and 0x244926 or 0x776646, nil, 17)
  theme.box(x - 2, y - 2, width + 4, height + 4, 0xfffbe6, 0x415e31, 17)
  theme.box(x, y, width, height, primary and 0x589c3e or 0xffedc5, nil, 15, callback and 1 or 0.55)
  theme.box(x + 17, y + 6, width - 34, 2, 0xffeb64, nil, 1)
  theme.text(label, x + 16, y, width - 32, height, height >= 60 and 26 or 20, "center",
    primary and 0xfffbef or 0x283b2c, true)
  if callback then
    theme.hit(view, x, y, width, height, callback)
  end
end

function theme.icon(view, x, y, size, path, callback, framed)
  if framed then
    theme.box(x, y + 3, size, size, 0x786c4a, nil, 13, 0.67)
    theme.box(x, y, size, size, 0xfff7db, 0xab996c, 13)
  end
  local inset = framed and 6 or 0
  theme.art(path, x + inset, y + inset, size - inset * 2, size - inset * 2)
  if callback then
    theme.hit(view, x, y, size, size, callback)
  end
end

function theme.header(view, height, caption, back)
  theme.box(0, 0, view.width, height, theme.base)
  theme.box(0, height - 1, view.width, 1, theme.border)
  if back then
    theme.icon(view, 4, 4, 44, "assets/shovey/controls/back.png", back, true)
  end
  theme.text(caption, 64, 0, view.width - 128, height, 22, "center", nil, true)
end

function theme.clip(view, x, y, width, height)
  view.clip = { x = x, y = y, width = width, height = height }
  love.graphics.setScissor(x, y, width, height)
end

function theme.unclip(view)
  view.clip = nil
  love.graphics.setScissor()
end

return theme
