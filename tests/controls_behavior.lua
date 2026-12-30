local settings = require("../game/ui/settings")
local store, staged = {}, {}
local writeFailed, flushFailed, stopped = false, false, 0
love = { filesystem = {
  read = function(name) return store[name] end,
  write = function(name, text)
    if writeFailed then return false end
    staged[name] = text
    return true
  end,
  flush = function()
    if flushFailed then return false end
    for name, text in pairs(staged) do store[name] = text end
    staged = {}
    return true
  end,
} }

local function relaunch()
  local view = {}
  settings.load(view)
  return view
end

local view = relaunch()
assert(not view.pad and not view.muted)
assert(settings.setPad(view, true) and view.pad and store.controls == "on")
view = relaunch()
assert(view.pad)
assert(settings.setPad(view, false) and not view.pad and store.controls == "off")
view = relaunch()
assert(not view.pad)

view.sound = { stop = function() stopped = stopped + 1 end }
assert(settings.setMuted(view, true) and view.muted and stopped == 1 and store.sound == "muted")
view = relaunch()
assert(view.muted and settings.setMuted(view, false) and not relaunch().muted and store.sound == "on")

writeFailed = true
assert(not settings.setPad(view, true) and not view.pad and not relaunch().pad)
writeFailed, flushFailed = false, true
assert(not settings.setMuted(view, true) and not view.muted and not relaunch().muted)
print("Controls: swipe/pad and sound preferences survive relaunch, muting stops playback and failed writes stay unacknowledged")

-- A held finger that swipes another way keeps moving in the new direction.
local controls = require("../game/play/controls")
local orientation = require("../game/ui/orientation")
for _, landscape in ipairs({ false, true }) do
  local grid = { cell = 40, landscape = landscape }
  local function way(visible) return orientation.BoardEngineDirection(visible, landscape) end
  local gesture = { x = 100, y = 100 }
  assert(controls.drag(gesture, grid, 130, 100) == way(2))
  assert(controls.drag(gesture, grid, 130, 130) == -1, "one swipe stays one step before the hold")
  assert(controls.hold(gesture, grid, 0, 1) == -1 and controls.hold(gesture, grid, 0, 1.2) == -1)
  assert(controls.hold(gesture, grid, 0, 1.31) == way(2))
  assert(controls.drag(gesture, grid, 135, 138) == -1, "a resting finger may wander")
  assert(controls.drag(gesture, grid, 180, 130) == -1, "more of the same direction adds no step")
  local now = 1.4
  for _, turn in ipairs({ { 180, 160, 3 }, { 150, 160, 0 }, { 150, 130, 1 }, { 180, 130, 2 }, { 150, 130, 0 } }) do
    local direction = way(turn[3])
    assert(controls.drag(gesture, grid, turn[1], turn[2]) == direction, "a held swipe turns")
    assert(controls.hold(gesture, grid, 0, now) == -1)
    assert(controls.hold(gesture, grid, 0, now + 0.17) == direction, "the new direction repeats")
    assert(controls.hold(gesture, grid, 0, now + 0.34) == direction)
    now = now + 0.4
  end
  local step, fire = controls.release(gesture, grid, 0, 150, 160)
  assert(step == -1 and not fire, "lifting the finger adds no step")
end
-- Sliding to another arm of the direction pad turns as well.
local play = require("../game/play/shovey_view")
local act, steps = play.act, {}
play.act = function(_, direction) steps[#steps + 1] = direction end
local held = { pad = true, now = 1, game = {}, rewards = {}, grid = { landscape = false },
  padBounds = { x = 0, y = 100, size = 150 } }
play.press(held, 125, 175)
play.move(held, 75, 175)
assert(held.gesture.outside and #steps == 1, "the middle of the pad pauses")
play.move(held, 75, 225)
assert(not held.gesture.outside and #steps == 2 and steps[1] == 2 and steps[2] == 3)
assert(controls.hold(held.gesture, held.grid, 0, 1.17) == 3)
play.move(held, 300, 225)
assert(held.gesture.outside and #steps == 2)
play.act = act
print("Controls: a held swipe or a slide across the pad turns and keeps moving")
os.exit(0)
