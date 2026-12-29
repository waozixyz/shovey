local selector = require("../game/ui/level_select")
require("../game/i18n/locales").load()
local reads, sets, labels, font = 0, 0, {}, nil
local function noop() end
love = { system = { getOS = function() return "Web" end } }
love.graphics = {
  rectangle = noop, circle = noop, line = noop, polygon = noop, setColor = noop,
  draw = noop, setScissor = noop, setLineWidth = noop,
  newImage = function()
    return { setFilter = noop, getWidth = function() return 64 end, getHeight = function() return 64 end,
      getDimensions = function() return 64, 64 end }
  end,
  newQuad = noop,
  newCanvas = function() return { renderTo = function(_, draw) draw() end } end,
  newFont = function(_, size)
    return { size = size, getHeight = function() return size end, getWidth = function(_, value)
      if tonumber(value) then reads = reads + 1 end
      return #value * size / 2
    end }
  end,
  setFont = function(value) font = value; sets = sets + 1 end,
  printf = function(value, x, y, width, align)
    if tonumber(value) then
      assert(align == "center" and #value * font.size / 2 <= width)
      labels[tonumber(value)] = font.size
    end
  end,
}
local view = { campaign = { count = 176 }, progress = { unlocked = 1, completed = {} },
  width = 390, height = 844, landscape = false, scroll = 1200, previews = {} }
local function draw()
  reads, sets, labels, view.targets = 0, 0, {}, {}
  selector.draw(view)
end
draw()
draw()
assert(labels[20] == 21 and reads == 0 and sets == 3)
for _, direction in ipairs({ 1, -1 }) do
  local before = labels
  view.scroll = view.scroll + direction * view.levelStep * 2
  draw()
  local entering = 0
  for number in pairs(labels) do
    if not before[number] then entering = entering + 1 end
  end
  print("One row, new labels and width reads", entering, reads)
  assert(entering == 3 and reads == entering)
  for number in pairs(before) do
    if not labels[number] then assert(not view.lockLabels[number]) end
  end
end
view.width, view.scroll = 130, 99999
draw()
assert(labels[176] == 18 and reads > 0)
draw()
assert(labels[176] == 18 and reads == 0)
view.width = 390
view.scroll = 99999
draw()
assert(labels[176] == 21 and reads > 0)
print("Level labels passed warm draws, scrolling and refitting on resize")
os.exit(0)
