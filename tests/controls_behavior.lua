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
os.exit(0)
