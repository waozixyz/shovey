-- Inspect actual rendered text, pictures and controls on private test displays.
local data = require("../levels/authoring")
local theme = require("../../game/ui/shovey_theme")
local atlas = require("../../game/ui/sprite_atlas")
local driver = {}
local folder = os.getenv("KRYON_TEST_DRIVER")
local serial, current
local function record(view, node)
  if not folder or not view.inspection then return end
  local left, top, right, bottom = node.x, node.y, node.x + node.width, node.y + node.height
  local clip = view.clip
  if clip then
    left, top = math.max(left, clip.x), math.max(top, clip.y)
    right, bottom = math.min(right, clip.x + clip.width), math.min(bottom, clip.y + clip.height)
  end
  left, top = math.max(0, left), math.max(0, top)
  right, bottom = math.min(view.width, right), math.min(view.height, bottom)
  node.visible = right > left and bottom > top
  node.visible_x, node.visible_y = left, top
  node.visible_width, node.visible_height = math.max(0, right - left), math.max(0, bottom - top)
  view.inspection[#view.inspection + 1] = node
end
function driver.begin(view)
  if not folder then return end
  current, view.inspection = view, {}
end
function driver.control(view, label, x, y, width, height, enabled, selected, key)
  record(view, { key = key or label, kind = "button", label = label, disabled = not enabled,
    selected = not not selected, x = x, y = y, width = width, height = height })
end
function driver.region(view, key, x, y, width, height)
  record(view, { key = key, kind = "region", x = x, y = y, width = width, height = height })
end
if folder then
  local drawText, drawArt, drawSprite = theme.text, theme.art, atlas.draw
  theme.text = function(label, x, y, width, height, ...)
    if current then record(current, { kind = "text", label = label, x = x, y = y, width = width, height = height }) end
    return drawText(label, x, y, width, height, ...)
  end
  theme.art = function(path, x, y, width, height, cover, ...)
    if current then
      local image = theme.image(path)
      local scale = cover and math.max(width / image:getWidth(), height / image:getHeight()) or math.min(width / image:getWidth(), height / image:getHeight())
      local w, h = image:getWidth() * scale, image:getHeight() * scale
      record(current, { key = path, kind = "image", detail = path,
        x = x + (width - w) / 2, y = y + (height - h) / 2, width = w, height = h })
    end
    return drawArt(path, x, y, width, height, cover, ...)
  end
  atlas.draw = function(sheet, name, landscape, x, y, width, height)
    if current then record(current, { kind = "image", detail = "assets/shovey/sprites/atlas.png", sprite = name,
      orientation = landscape and "landscape" or "portrait", x = x, y = y, width = width, height = height }) end
    return drawSprite(sheet, name, landscape, x, y, width, height)
  end
end
function driver.pump(view)
  if not folder then return end
  local command = data.read(folder .. "/command")
  if not command or command == serial then return end
  serial = command
  local number, verb = string.match(command, "^(%d+)\t([^\t\n]+)")
  if not number then return end
  local nodes = {}
  if verb == "tree" then
    for _, node in ipairs(view.inspection or {}) do nodes[#nodes + 1] = node end
    for _, target in ipairs(view.targets) do
      local found = false
      for _, node in ipairs(nodes) do if node.kind == "button" and node.key == target.id then found = true; break end end
      if not found then
        local label = tostring(target.id)
        if type(target.id) == "number" then
          for _, node in ipairs(view.inspection or {}) do
            if node.kind == "text" and node.x >= target.x and node.y >= target.y and
              node.x + node.width <= target.x + target.width and node.y + node.height <= target.y + target.height then
              label = node.label; break
            end
          end
        end
        nodes[#nodes + 1] = { key = target.id, kind = "button", label = label, visible = true, disabled = false,
          selected = target.id == "map-level-" .. tostring(view.mapLevel),
          x = target.x, y = target.y, width = target.width, height = target.height,
          visible_x = target.left, visible_y = target.top, visible_width = target.right - target.left, visible_height = target.bottom - target.top }
      end
    end
  end
  local state = view.state
  data.write(folder .. "/reply", data.json({ serial = tonumber(number), ok = verb == "tree", nodes = nodes,
    place = state and state.current, selector = not not view.selector, map = not not view.selectorMap,
    playing = state and not not state.play, proven = state and not not state:proven() }))
end
return driver
