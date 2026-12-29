local locales = require("../i18n/locales")
local theme = {
  background = 0xf5ecd9, base = 0xfff7e5, textColor = 0x283b2c,
  selected = 0x3e6e46, selectedText = 0xfff8e9, border = 0xc7b692,
  danger = 0xa0302a, warning = 0xb77716, primary = 0x447f2e, disabled = 0x676750,
  field = 0x8f7d50,
}
local images, fonts, colors = {}, {}, {}
local localizedFonts = { ja = true, ko = true, zh = true }

-- Embedded games draw inside a host-owned viewport. Only standalone games
-- own offscreen buffers, so retain the painter itself in a hosted scene.
function theme.picture(width, height, paint)
  if not love.graphics.newCanvas then return paint end
  local image = love.graphics.newCanvas(width, height)
  image:renderTo(paint)
  return image
end

function theme.drawPicture(image, x, y, sx, sy)
  if type(image) == "function" then
    love.graphics.push("all")
    love.graphics.translate(x, y)
    if sx then love.graphics.scale(sx, sy) end
    image()
    love.graphics.pop()
  elseif sx then
    love.graphics.draw(image, x, y, 0, sx, sy)
  else
    love.graphics.draw(image, x, y)
  end
end

function theme.color(rgb, alpha)
  local color = colors[rgb]
  if not color then
    color = { math.floor(rgb / 65536) / 255, math.floor(rgb / 256) % 256 / 255, rgb % 256 / 255 }
    colors[rgb] = color
  end
  love.graphics.setColor(color[1], color[2], color[3], alpha or 1)
end

-- Triangles keep the concave stars consistent in native and web renderers.
local starPoints = {}
for point = 0, 9 do
  local angle = -math.pi / 2 + point * math.pi / 5
  local radius = point % 2 == 0 and 1 or 0.46
  starPoints[point + 1] = { math.cos(angle) * radius, math.sin(angle) * radius }
end

local function drawStar(x, y, radius, earned)
  for layer = 1, 2 do
    local offset = layer == 1 and math.min(3, radius * 0.1) or 0
    theme.color(earned and (layer == 1 and 0xbb7b25 or 0xffd46a) or (layer == 1 and 0xc0b79e or 0xe8e2cf))
    for point = 1, 10 do
      local a, b = starPoints[point], starPoints[point % 10 + 1]
      if earned and layer == 2 and point == 5 then theme.color(0xf1b83f) end
      love.graphics.polygon("fill", x, y + offset,
        x + a[1] * radius, y + a[2] * radius + offset,
        x + b[1] * radius, y + b[2] * radius + offset)
    end
  end
end

-- The level list uses one fixed size. Prepare both states before the scroll
-- clip is active, keeping animated and differently sized stars procedural.
local stars
function theme.prepareStars(radius)
  if not love.graphics.newCanvas or (stars and stars.radius == radius) then return end
  local center = math.ceil(radius) + 1
  stars = { radius = radius, center = center }
  for _, earned in ipairs({ false, true }) do
    local image = love.graphics.newCanvas(center * 2, center * 2 + 3)
    image:renderTo(function() drawStar(center, center, radius, earned) end)
    stars[earned] = image
  end
end

function theme.star(x, y, radius, earned)
  if stars and radius == stars.radius then
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(stars[earned], x - stars.center, y - stars.center)
  else
    drawStar(x, y, radius, earned)
  end
end

function theme.box(x, y, width, height, fill, border, radius, alpha)
  theme.color(fill, alpha)
  if radius then
    love.graphics.rectangle("fill", x, y, width, height, radius, radius, 12)
  else
    love.graphics.rectangle("fill", x, y, width, height)
  end
  if border then
    theme.color(border)
    love.graphics.rectangle("line", x + 0.5, y + 0.5, width - 1, height - 1, radius or 0, radius or 0, 12)
  end
end

function theme.fontPath(code)
  code = code or locales.code()
  if localizedFonts[code] then return "assets/shovey/fonts/" .. code .. ".otf" end
  if love.system and love.system.getOS() == "Web" then return "assets/shovey/fonts/common.otf" end
end

function theme.font(size, code)
  code = code or locales.code()
  local family = localizedFonts[code] and code or "common"
  local sizes = fonts[family]
  if not sizes then
    sizes = {}
    fonts[family] = sizes
  end
  if not sizes[size] then
    local path = theme.fontPath(code)
    sizes[size] = path and love.graphics.newFont(path, size) or love.graphics.newFont(size)
  end
  return sizes[size]
end

function theme.fittedFont(text, width, size, code)
  local font = theme.font(size, code)
  while size > 12 and font:getWidth(text) > width do
    size = size - 1
    font = theme.font(size, code)
  end
  return font
end

function theme.text(text, x, y, width, height, size, align, color, fit, code)
  if not text or text == "" or width <= 0 or height <= 0 then
    return
  end
  local font = fit and theme.fittedFont(text, width, size, code) or theme.font(size, code)
  love.graphics.setFont(font)
  theme.color(color or theme.textColor)
  love.graphics.printf(text, x, y + (height - font:getHeight()) / 2, width, align or "center")
end

local function imageInfo(path)
  local info = images[path]
  if not info then
    local image = love.graphics.newImage(path)
    image:setFilter("linear", "linear")
    info = { image = image, width = image:getWidth(), height = image:getHeight() }
    images[path] = info
  end
  return info
end

function theme.image(path)
  return imageInfo(path).image
end

function theme.cached(path)
  return images[path] ~= nil
end

function theme.art(path, x, y, width, height, cover, tint)
  local info = imageInfo(path)
  local imageWidth, imageHeight = info.width, info.height
  local scale = cover and math.max(width / imageWidth, height / imageHeight) or
    math.min(width / imageWidth, height / imageHeight)
  theme.color(tint or 0xffffff)
  love.graphics.draw(info.image, x + (width - imageWidth * scale) / 2,
    y + (height - imageHeight * scale) / 2, 0, scale, scale)
end

-- Passing false for the radius registers an invisible click surface.
function theme.hit(view, x, y, width, height, action, radius, id)
  local left, top, right, bottom = x, y, x + width, y + height
  local clip = view.clip
  if clip then
    left, top = math.max(left, clip.x), math.max(top, clip.y)
    right, bottom = math.min(right, clip.x + clip.width), math.min(bottom, clip.y + clip.height)
  end
  if right > left and bottom > top then
    view.targets[#view.targets + 1] = {
      id = id or #view.targets + 1, x = x, y = y, width = width, height = height,
      left = left, top = top, right = right, bottom = bottom, clip = clip,
      radius = radius == false and 0 or math.min(radius or 8, width / 2, height / 2),
      surface = radius == false, action = action,
    }
  end
end

function theme.inside(area, x, y)
  return area and x >= area.x and x < area.x + area.width and y >= area.y and y < area.y + area.height
end

function theme.targetAt(view, x, y)
  for index = #view.targets, 1, -1 do
    local target = view.targets[index]
    if x >= target.left and x < target.right and y >= target.top and y < target.bottom then
      local r = target.radius
      local dx = math.max(target.x + r - x, x - (target.x + target.width - r), 0)
      local dy = math.max(target.y + r - y, y - (target.y + target.height - r), 0)
      if dx * dx + dy * dy <= r * r then
        return target
      end
    end
  end
end

function theme.sameTarget(a, b)
  return a and b and a.id == b.id and a.x == b.x and a.y == b.y and
    a.width == b.width and a.height == b.height and a.surface == b.surface
end

function theme.buttonFeedback(view)
  local pointer = view.pointer
  local target = view.mouseX and theme.targetAt(view, view.mouseX, view.mouseY)
  local active = target and not target.surface and
    (not pointer or (not pointer.scrolled and theme.sameTarget(pointer.target, target)))
  local hand = not not active or not not view.padHover or (view.page == "profile" and view.profileHand == true)
  if view.handCursor and view.handActive ~= hand then
    view.handActive = hand
    if hand then love.mouse.setCursor(view.handCursor) else love.mouse.setCursor() end
  end
  if not active then return end
  local clip = target.clip
  -- Only a target cut off by its list needs the clip.
  if target.left == target.x and target.top == target.y and target.right == target.x + target.width and
    target.bottom == target.y + target.height then clip = nil end
  if clip then love.graphics.setScissor(clip.x, clip.y, clip.width, clip.height) end
  theme.color(pointer and 0x162418 or 0xfffae7, pointer and 0.2 or 0.14)
  love.graphics.rectangle("fill", target.x, target.y, target.width, target.height, target.radius, target.radius, 12)
  if clip then love.graphics.setScissor() end
end

function theme.action(view, x, y, width, height, label, callback, primary)
  theme.box(x - 2, y + 2, width + 4, height + 4, primary and 0x244926 or 0x776646, nil, 17)
  theme.box(x - 2, y - 2, width + 4, height + 4, 0xfffbe6, 0x415e31, 17)
  theme.box(x, y, width, height, primary and theme.primary or 0xffedc5, nil, 15, callback and 1 or 0.55)
  theme.box(x + 17, y + 6, width - 34, 2, 0xffeb64, nil, 1)
  theme.text(label, x + 16, y, width - 32, height, height >= 60 and 26 or 20, "center",
    primary and 0xfffbef or 0x283b2c, true)
  if callback then
    theme.hit(view, x, y, width, height, callback, 15, label)
  end
end

function theme.choice(view, x, y, width, height, label, callback, selected, filled, code)
  local fill = selected and (filled and 0x4f7956 or 0xd8d8c1) or 0xd6d5bf
  if not callback then fill = 0xeae6d1 end
  theme.box(x, y, width, height, fill, nil, height / 2)
  local color = selected and filled and theme.selectedText or (not callback and theme.disabled or nil)
  theme.text(label, x + 8, y, width - 16, height, 16, "center", color, true, code)
  if callback then theme.hit(view, x, y, width, height, callback, height / 2, label) end
end

-- Keep the same raised gold rim on the garden and puzzle controls. Draw
-- artwork separately so each illustration can use its own optical inset.
function theme.toolFrame(view, x, y)
  if not view.toolFrame then
    view.toolFrame = theme.picture(44, 44, function()
      theme.box(0, 2, 44, 42, 0x100c24, nil, 14)
      theme.box(0, 0, 44, 42, 0xa46032, nil, 14)
      theme.box(0, 0, 44, 40, 0xffce72, 0xffedb3, 14)
      theme.box(2, 2, 40, 37, 0x24315a, 0x503253, 12)
      theme.box(4, 3, 36, 17, 0x39497a, nil, 10)
    end)
  end
  theme.color(0xffffff)
  theme.drawPicture(view.toolFrame, x, y)
end

function theme.icon(view, x, y, size, path, callback, framed)
  if framed then
    theme.box(x, y + 3, size, size, 0x786c4a, nil, 13, 0.67)
    theme.box(x, y, size, size, 0xfff7db, 0xab996c, 13)
  end
  local inset = framed and 6 or 0
  theme.art(path, x + inset, y + inset, size - inset * 2, size - inset * 2)
  if callback then
    theme.hit(view, x, y, size, size, callback, framed and 13 or 8, path)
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

function theme.rewardGlow(x, y, width, height, now)
  local pulse = 0.5 + 0.5 * math.sin(now * 1.8)
  local size = math.min(width, height)
  for ring = 0, 3 do
    local grow = size * (0.05 + (3 - ring) * 0.045) * (0.85 + 0.15 * pulse)
    theme.box(x - grow, y - grow, width + grow * 2, height + grow * 2,
      0xffda7e, nil, size * 0.3 + grow, (13 + 12 * pulse) / 255)
  end
end

local sparkleX, sparkleY = { 0.3, 0.58, 0.72, 0.46 }, { 0.52, 0.43, 0.58, 0.63 }

function theme.goldSparkles(x, y, width, height, now)
  local line = math.max(1, width * 0.018)
  for point = 1, 4 do
    local pulse = 0.5 + 0.5 * math.sin(now * 2.4 + (point - 1) * 1.7)
    local arm = width * (0.035 + 0.025 * pulse)
    local px, py = x + width * sparkleX[point], y + height * sparkleY[point]
    local alpha = (95 + 160 * pulse) / 255
    theme.box(px - arm, py - line / 2, arm * 2, line, 0xfff7b9, nil, line / 2, alpha)
    theme.box(px - line / 2, py - arm, line, arm * 2, 0xfff7b9, nil, line / 2, alpha)
  end
end

function theme.clip(view, x, y, width, height)
  view.clip = { x = x, y = y, width = width, height = height }
  love.graphics.setScissor(x, y, width, height)
end

function theme.scrollClip(view, x, y, width, height)
  theme.clip(view, x, y, width, height)
  view.scrollArea = view.clip
end

function theme.unclip(view)
  view.clip = nil
  love.graphics.setScissor()
end

return theme
