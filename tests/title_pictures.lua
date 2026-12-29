-- Draw the title with its kept buttons and with new ones, and compare the
-- pictures and what can be tapped. Built and run by title_test.sh.
local chest = require("../game/shop/daily_chest")
local locales = require("../game/i18n/locales")
local title = require("../game/ui/title")
local wallet = require("../game/shop/shop_state")

function love.conf(settings)
  settings.identity = "shovey-title"
  settings.window.width, settings.window.height = 320, 320
end

local ready = false
chest.ready = function() return ready end
wallet.dewBalance = function() return 12500000 end

local function draw(canvas, view)
  view.targets = {}
  canvas:renderTo(function()
    love.graphics.clear(0, 0, 0, 1)
    title.draw(view)
  end)
  return canvas:newImageData()
end

local function same(a, b, name)
  local worst, different = 0, 0
  for y = 0, a:getHeight() - 1 do
    for x = 0, a:getWidth() - 1 do
      local r1, g1, b1 = a:getPixel(x, y)
      local r2, g2, b2 = b:getPixel(x, y)
      local off = math.max(math.abs(r1 - r2), math.abs(g1 - g2), math.abs(b1 - b2))
      if off > 0.001 then different = different + 1 end
      worst = math.max(worst, off)
    end
  end
  print(name, "different pixels", different, "largest step of 255", string.format("%.0f", worst * 255))
  assert(worst <= 3 / 255, name .. " looks different")
end

function love.load()
  assert(love.filesystem.setSource("."))
  locales.load()
  local newCanvas = love.graphics.newCanvas
  for _, size in ipairs({ { 360, 640 }, { 391, 777 }, { 800, 451 } }) do
    local width, height = size[1], size[2]
    local canvas = newCanvas(width, height)
    local view = { width = width, height = height, now = 3.7, coins = 45, skin = 0, history = {},
      offerControls = false, playedLevel = 3, latestLevel = function() return 107 end }
    draw(canvas, view)
    for step = 1, 4 do
      ready = step == 2
      if step == 3 then view.coins = 60 elseif step == 4 then view.skin = 2 end
      view.now = view.now + 0.37
      local kept = draw(canvas, view)
      local targets, image = view.targets, view.titleButtons.image
      assert(draw(canvas, view) and view.titleButtons.image == image)
      love.graphics.newCanvas = nil
      local fresh = draw(canvas, view)
      love.graphics.newCanvas = newCanvas
      same(kept, fresh, width .. "x" .. height .. " " .. step)
      assert(#targets == #view.targets and #targets == 9)
      for index, target in ipairs(targets) do
        local other = view.targets[index]
        assert(target.id == other.id and target.x == other.x and target.y == other.y and target.width == other.width)
      end
    end
  end
  print("Title: kept buttons match new ones in twelve pictures")
  love.event.quit()
end
