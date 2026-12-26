local theme = require("../game/ui/shovey_theme")
local loads, reads, draws, colors = 0, 0, 0, {}
love = { system = { getOS = function() return "Web" end } }
love.graphics = {
  newFont = function(path, size) return { path = path, size = size } end,
  newImage = function(path)
    loads = loads + 1
    return {
      path = path, setFilter = function() end,
      getWidth = function() reads = reads + 1 return 20 end,
      getHeight = function() reads = reads + 1 return 10 end,
    }
  end,
  draw = function(image, x, y, angle, sx, sy)
    draws = draws + 1
    assert(image == theme.image("icon") and angle == 0 and sx == sy)
    if draws == 1 then assert(x == 0 and y == 5 and sx == 1)
    else assert(x == -10 and y == 0 and sx == 2) end
  end,
  setColor = function(r, g, b, a) colors[#colors + 1] = { r, g, b, a } end,
}
local common = theme.font(16, "en")
assert(common.path == "assets/shovey/fonts/common.otf" and common.size == 16)
assert(theme.font(16, "es") == common and theme.font(18, "en") ~= common)
for _, code in ipairs({ "ja", "ko", "zh" }) do
  local font = theme.font(16, code)
  assert(font.path == "assets/shovey/fonts/" .. code .. ".otf" and theme.font(16, code) == font)
end
assert(theme.font(16, "en") == common)
theme.color(0x123456, 0)
theme.color(0x123456, 0.5)
theme.color(0x123456)
for i, alpha in ipairs({ 0, 0.5, 1 }) do
  local c = colors[i]
  assert(c[1] == 18 / 255 and c[2] == 52 / 255 and c[3] == 86 / 255 and c[4] == alpha)
end
assert(not theme.cached("icon"))
theme.art("icon", 0, 0, 20, 20, false)
theme.art("icon", 0, 0, 20, 20, true)
assert(theme.cached("icon") and loads == 1 and reads == 2 and draws == 2)
local canvases, triangles, icons = 0, 0, {}
love.graphics.newCanvas = function()
  canvases = canvases + 1
  return { renderTo = function(_, paint) paint() end }
end
love.graphics.polygon = function() triangles = triangles + 1 end
love.graphics.draw = function(image, x, y)
  assert(image and x == 10 and y == 30)
  icons[#icons + 1] = image
end
for _, earned in ipairs({ false, true, false }) do
  theme.prepareStars(9)
  theme.star(20, 40, 9, earned)
end
assert(canvases == 2 and triangles == 40 and #icons == 3)
assert(icons[1] == icons[3] and icons[1] ~= icons[2])
theme.star(20, 40, 22, true)
assert(triangles == 60 and #icons == 3)
print("Theme cache passed font, color, fit, cover and rating checks")
os.exit(0)
