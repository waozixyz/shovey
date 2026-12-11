-- Whole-window Love host for the portable Classic/editor module. It drives
-- the current app lifecycle and forwards input only to this opened instance.
local bridge = require("./player_guest.ts")
local provider = require("./player_host")
local codec = require("./editor/codec")
local surface = {}
function surface.open(image, editor, directory, migrate)
  local frame = { width = 1, height = 1, dt = 0, focused = false, x = 0, y = 0, keys = {}, events = {} }
  local host = provider.create(function() return frame end, directory, migrate)
  local app = bridge.openShoveyGuest(image, editor, host)
  if not app then return nil end
  local game = { identity = app.identity }
  local function lifecycle(request)
    local reply = app.command(codec.encode(request))
    local value = codec.read(reply)
    assert(value and value.code == 0, "Shovey lifecycle failed")
    return value.reply
  end
  function game.draw(dt, language)
    frame.width, frame.height = love.graphics.getDimensions()
    frame.dt, frame.focused = math.max(0, math.min(dt, 1)), love.window.hasFocus()
    frame.x, frame.y = love.mouse.getPosition()
    frame.keys = {}
    for _, key in ipairs({ "lctrl", "rctrl", "lgui", "rgui", "lshift", "rshift", "lalt", "ralt" }) do
      if love.keyboard.isDown(key) then frame.keys[#frame.keys + 1] = key end
    end
    assert(app.view({ x = 0, y = 0, width = frame.width, height = frame.height }), "Shovey view failed")
    return lifecycle({ mode = 2, language = language }) ~= "leave"
  end
  local function input(event) return lifecycle({ mode = 3, command = codec.encode(event) }) ~= "leave" end
  function game.keypressed(key) return input({ op = "key", key = key }) end
  function game.keyreleased(key) return input({ op = "key-up", key = key }) end
  function game.textinput(text) return input({ op = "text", text = text }) end
  function game.textedited(text) return input({ op = "composition", text = text }) end
  function game.mousepressed(x, y, button, touch)
    return button ~= 1 or input({ op = "press", x = x, y = y, touch = touch == true })
  end
  function game.mousereleased(x, y, button, touch)
    return button ~= 1 or input({ op = "release", x = x, y = y, touch = touch == true })
  end
  function game.mousemoved(x, y, _, _, touch) return input({ op = "move", x = x, y = y, touch = touch == true }) end
  function game.wheelmoved(x, y) return input({ op = "wheel", x = x, y = y }) end
  function game.back() return lifecycle({ mode = 5 }) == "handled" end
  function game.save() return lifecycle({ mode = 4 }) == "saved" end
  function game.close() app.close() end
  return game
end
return surface
