-- Preserve the private editor's semantic inspection protocol for GUI tests.
local data = require("../levels/authoring")
local driver = {}
local folder = os.getenv("KRYON_TEST_DRIVER")
local serial

function driver.pump(view)
  if not folder or not view.state then return end
  local command = data.read(folder .. "/command")
  if not command or command == serial then return end
  serial = command
  local number, verb = string.match(command, "^(%d+)\t([^\t\n]+)")
  if not number then return end
  local nodes = {}
  if verb == "tree" then
    for index, target in ipairs(view.targets) do
      nodes[#nodes + 1] = { key = index, kind = "button", label = tostring(target.id), visible = true, disabled = false,
        x = target.x, y = target.y, width = target.width, height = target.height,
        visible_x = target.left, visible_y = target.top, visible_width = target.right - target.left, visible_height = target.bottom - target.top }
    end
    nodes[#nodes + 1] = { kind = "text", label = view.statusText or "", visible = true }
  end
  local state = view.state
  data.write(folder .. "/reply", data.json({ serial = tonumber(number), ok = verb == "tree", nodes = nodes,
    place = state.current, selector = not not view.selector, map = not not view.selectorMap, playing = not not state.play, proven = not not state:proven() }))
end

return driver
