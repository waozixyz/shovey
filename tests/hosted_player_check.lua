-- Current replacement for the old Inbe dock/navigation integration fixture.
local bridge = require("../game/player_guest.ts")
local host = require("../game/player_host")
local codec = require("../game/editor/codec")
local images = assert(os.getenv("SHOVEY_GUEST_IMAGES"))
local control = assert(os.getenv("SHOVEY_HOSTED_CONTROL"))
local route = assert(os.getenv("SHOVEY_HOSTED_ROUTE"))
local area = { x = 96, y = 88, width = 480, height = 820 }
local frame = { width = area.width, height = area.height, dt = 1 / 30, focused = true, x = 0, y = 0, keys = {}, events = {} }
local app, provider, finished
local expectedOwner = os.getenv("SHOVEY_HOSTED_OWNER") or "local"
local savedOwner = expectedOwner == "local" and "" or expectedOwner
local function write(name, text)
  local file = assert(io.open(control .. "/" .. name, "w")); assert(file:write(text)); file:close()
end
local function read(name)
  local file = io.open(control .. "/" .. name, "r")
  if not file then return nil end
  local text = file:read("*a"); file:close(); return text
end
local function send(value)
  local text = codec.encode(value)
  local reply = assert(app.command(text), "Guest rejected " .. text)
  return codec.read(reply) or reply
end
local function key(name)
  assert(send({ mode = 3, command = codec.encode({ op = "key", key = name }) }).reply == "ok")
  assert(send({ mode = 3, command = codec.encode({ op = "key-up", key = name }) }).reply == "ok")
end
local function click(x, y)
  for _, op in ipairs({ "press", "release" }) do
    assert(send({ mode = 3, command = codec.encode({ op = op, x = x, y = y }) }).reply == "ok")
  end
end
-- Keep the host callbacks, guest instances and draft records on one stack
-- for their entire lifetime, including while the test examines a frame.
local function frames(count)
  for _ = 1, count do
    love.event.pump()
    love.draw()
    love.graphics.present()
  end
end
local function scene(name)
  frames(4); write("status", name)
  repeat love.event.pump(); love.timer.sleep(.01) until read("continue") == name
end
local function open(editor)
  os.remove(control .. "/platform-called")
  os.remove(control .. "/profile-drawn")
  provider = host.create(function() return frame end, editor and "editor" or "classic", function() return true end)
  local platform, profile = provider.platform, provider.profile
  provider.platform = function() write("platform-called", "yes"); return platform() end
  provider.profile = function(request)
    write("profile-last", request)
    local value = codec.read(request)
    if value.method == "draw" then
      local x, y, width, height = unpack(value.args)
      assert(x >= area.x and y >= area.y and x + width <= area.x + area.width and y + height <= area.y + area.height,
        "Entity must use the host content rectangle")
      write("profile-drawn", "yes")
    end
    return profile(request)
  end
  local flush, writeFile = provider.flush, provider.write
  provider.flush = function() if read("fail-flush") then return false end; return flush() end
  provider.write = function(name, text)
    if name == "local.campaign" and read("fail-checkpoint") then return false end
    if read("fail-write") and string.sub(name, -6) == ".level" then return false end
    return writeFile(name, text)
  end
  app = assert(bridge.openShoveyGuest(images .. (editor and "/shovey-editor.zx" or "/shovey.zx"), editor, provider))
  assert(not read("platform-called"), "Identity probing must not use host authority")
  assert(app.identity.id == (editor and "shovey-editor" or "shovey"))
  local identity = send({ mode = 1 })
  assert(identity.code == 0x41505031 and identity.identity.id == app.identity.id)
  assert(app.view(area))
end
local function close()
  assert(send({ mode = 4 }).reply == "saved")
  app.close(); app = nil
  assert(not love.keyboard.hasTextInput(), "Closing the guest must hide its keyboard")
end
local function campaign(level, won)
  local saved = assert(provider.read("local.campaign"), "Real gameplay must save its checkpoint")
  assert(string.sub(saved, 1, 2) == "C6")
  assert(tonumber(string.sub(saved, 1009, 1010), 16) == level, "Guest opened the wrong level")
  if won then
    assert(string.sub(saved, 7, 7) == "1", "Win must record Classic level 1")
    assert(string.sub(saved, 1035, 1036) == "01", "Level 1 must be won")
  end
  return saved
end
local function editorIndex()
  return codec.read(assert(provider.read("editor/accounts/" .. expectedOwner .. "/index.json")))
end
local function editorLifecycle()
  write("progress", "opening-editor")
  open(true); frames(20); scene("editor-home")
  local status = codec.read(assert(provider.entity("levelRecords", '{"operation":"status"}')))
  assert(status.status == "done" and status.account == expectedOwner, "Editor must use the selected real Entity owner")
  assert(send({ mode = 4 }).reply == "saved")
  write("fail-flush", "yes")
  assert(send({ mode = 4 }).reply == "failed", "A failed host flush must not report saved")
  os.remove(control .. "/fail-flush")
  assert(send({ mode = 4 }).reply == "saved", "Save must recover with the host flush")
  write("progress", "flush-failure-recovery")
  click(area.width / 2, 708); frames(20)
  local catalog = editorIndex()
  assert(catalog.owner == savedOwner and #catalog.catalog.levels == 1 and catalog.catalog.next == 2)
  local first = catalog.catalog.levels[1]
  assert(type(first.record) == "string" and #first.record == 32, "Entity must allocate the draft record")
  local prefix = "editor/accounts/" .. expectedOwner .. "/"
  local firstLevel = assert(provider.read(prefix .. first.record .. ".level"))
  assert(string.sub(firstLevel, 1, 3) == "E1\n", "The real board must be saved")
  assert(not provider.read("local.campaign"), "Editor storage must be separate from Classic")
  if expectedOwner ~= "local" then assert(not provider.read("editor/accounts/local/index.json"), "Signed-in drafts must not enter the local account") end
  write("progress", "entity-draft-created")
  scene("editor-board")
  click(80, 609); frames(2)
  assert(love.keyboard.hasTextInput(), "The real name field must open text input")
  close()
  write("progress", "focused-close-cleanup")
  open(true); frames(20)
  catalog = editorIndex()
  assert(#catalog.catalog.levels == 1 and catalog.catalog.levels[1].record == first.record, "Reopening must retain the Entity-backed draft")
  assert(provider.read(prefix .. first.record .. ".level") == firstLevel)
  write("fail-write", "yes")
  click(area.width / 2, 708); frames(8)
  catalog = editorIndex()
  assert(#catalog.catalog.levels == 1 and catalog.catalog.next == 2, "A failed draft write must not create a phantom entry")
  assert(provider.read(prefix .. first.record .. ".level") == firstLevel, "A failed new draft must not overwrite the previous board")
  write("progress", "write-failure-rollback")
  os.remove(control .. "/fail-write")
  click(area.width / 2, 708); frames(20)
  catalog = editorIndex()
  assert(#catalog.catalog.levels == 2 and catalog.catalog.next == 3, "Creating a draft must recover without skipping its local ID")
  local second = catalog.catalog.levels[2]
  assert(second.id == 2 and second.record ~= first.record and #second.record == 32)
  assert(provider.read(prefix .. second.record .. ".level"))
  write("progress", "write-retry-created")
  click(80, 609); frames(2)
  assert(love.keyboard.hasTextInput())
  assert(send({ mode = 3, command = codec.encode({ op = "text", text = "星の庭" }) }).reply == "ok")
  frames(2); key("return"); frames(20)
  catalog = editorIndex()
  assert(catalog.catalog.levels[2].name == "星の庭", "Committed Unicode names must persist: " .. codec.encode(catalog.catalog))
  assert(not love.keyboard.hasTextInput(), "Committing the name must hide text input")
  local queued = codec.read(assert(provider.read(prefix .. second.record .. ".queued")))
  assert(queued.title == "星の庭" and queued.edition == "classic" and #queued.levels == 1, "The queued Entity document must contain the saved level name")
  assert(send({ mode = 5 }).reply == "handled"); frames(4)
  assert(send({ mode = 5 }).reply == "unhandled", "Editor root must return to its host")
  close()
  open(true); frames(25)
  catalog = editorIndex()
  assert(#catalog.catalog.levels == 2 and catalog.catalog.levels[2].name == "星の庭", "Reopening must retain the renamed Entity-backed catalog")
  assert(provider.read(prefix .. first.record .. ".level") == firstLevel)
  close()
  write("progress", "editor-lifecycle-complete")
end
local function scenario()
  scene("host-before")
  open(false); frames(12); scene("classic-title")
  click(34, 34); frames(20); scene("classic-profile")
  assert(read("profile-drawn") == "yes", "Real Entity profile was not rendered: " .. tostring(read("profile-last")))
  key("escape"); frames(4)
  assert(provider.profile(codec.encode({ method = "isOpen", args = {} })) ~= "ok", "Leaving Profile must close the real Entity view")
  key("return"); frames(45)
  campaign(1)
  assert(send({ mode = 4 }).reply == "saved", "Classic must save before its first move")
  write("fail-flush", "yes")
  assert(send({ mode = 4 }).reply == "failed", "Classic must report a failed host flush")
  os.remove(control .. "/fail-flush")
  assert(send({ mode = 4 }).reply == "saved", "Classic save must recover after a failed flush")
  assert(provider.read("level-updates") == nil)
  local before = campaign(1)
  key("left"); frames(2)
  assert(campaign(1) == before, "Download question must block board input")
  scene("classic-question")
  click(area.width / 4, (area.height - 188) / 2 + 142); frames(4)
  assert(provider.read("level-updates") == "off", "Not now must persist its choice")
  for _ = 1, 4 do key("return"); frames(2) end
  local function resize(name, width, height)
    area.width, area.height = width, height
    frame.width, frame.height = width, height
    frames(15)
    local target = love.graphics.newCanvas(800, 1000, { dpiscale = 2.75 })
    target:renderTo(function() love.draw() end)
    write(name .. ".png", target:newImageData():encode("png"):getString())
    target:release()
    scene(name)
    assert(campaign(1) == before, "Resize changed the checkpoint")
  end
  resize("portrait", 480, 820)
  resize("landscape", 660, 390)
  resize("narrow", 377, 661)
  resize("restored", 480, 820)
  local keys = { ["0"] = "left", ["1"] = "up", ["2"] = "right", ["3"] = "down" }
  write("fail-checkpoint", "yes")
  key(assert(keys[string.sub(route, 1, 1)])); frames(5)
  assert(campaign(1) == before, "A failed move save must preserve the first checkpoint")
  assert(send({ mode = 4 }).reply == "failed", "A flush cannot save a rejected checkpoint")
  os.remove(control .. "/fail-checkpoint")
  assert(send({ mode = 4 }).reply == "saved", "Classic must retry the rejected checkpoint")
  local moved = campaign(1)
  assert(moved ~= before, "Retry must save the move")
  close(); open(false); frames(12); key("return"); frames(45)
  assert(campaign(1) == moved, "Reopening Classic must retain the saved move")
  for at = 2, #route do key(assert(keys[string.sub(route, at, at)])); frames(5) end
  frames(60); campaign(1, true); scene("classic-won")
  key("return"); frames(60); campaign(2); scene("classic-next")
  local handled = 0
  for _ = 1, 8 do
    if send({ mode = 5 }).reply == "unhandled" then break end
    handled = handled + 1; write("progress", "classic-back-" .. handled); frames(2)
  end
  assert(handled > 0 and handled < 8, "Classic must return through its pages to the host")
  close()
  editorLifecycle(); scene("host-after")
  finished = true
end
function love.update()
  if not finished then scenario() end
  if read("host-clicked") ~= "yes" then return end
  write("status", "done")
  print("Hosted Classic/editor: bounded viewport, unchanged host graphics, real Entity profile, question, win/advance, real account drafts, Unicode save/reopen, failure recovery, close cleanup and working host return passed")
  os.exit(0)
end
function love.conf(conf)
  conf.identity = "shovey-hosted-check"
  conf.window.title = "Shovey hosted integration"
  conf.window.width, conf.window.height = 800, 1000
end
function love.mousepressed(x, y, button)
  if button == 1 and not app and x >= 608 and x < 760 and y >= 936 and y < 980 then write("host-clicked", "yes") end
end
function love.draw()
  local g = love.graphics
  g.origin(); g.setScissor(); g.setColor(0.10, 0.15, 0.25, 1); g.rectangle("fill", 0, 0, 800, 1000)
  for index = 0, 39 do
    g.setColor(index / 40, 0.35, 1 - index / 40, 1); g.rectangle("fill", index * 20, 0, 20, 64)
  end
  g.setColor(0.3, 0.7, 0.4, 1); g.rectangle("fill", 608, 936, 152, 44)
  g.setColor(1, 1, 1, 1); g.print("Host apps", 626, 948)
  local font = g.getFont()
  g.translate(7, 9); g.setScissor(32, 24, 736, 952); g.setColor(.2, .3, .4, .5); g.setLineWidth(3)
  if app then
    assert(app.view(area))
    local reply = send({ mode = 2, language = "en" })
    assert(reply.code == 0 and reply.reply == "ok", "Every hosted frame must finish: " .. codec.encode(reply))
  end
  local r, green, b, a = g.getColor()
  assert(math.abs(r - .2) < .001 and math.abs(green - .3) < .001 and math.abs(b - .4) < .001 and math.abs(a - .5) < .001)
  assert(g.getFont() == font and g.getLineWidth() == 3, "Guest changed host font or line width")
  local x, y, w, h = g.getScissor()
  assert(x == 32 and y == 24 and w == 736 and h == 952, "Guest changed host scissor")
  x, y = g.transformPoint(0, 0); assert(x == 7 and y == 9, "Guest changed host transform")
  g.origin(); g.setScissor(); g.setColor(1, 1, 1, 1)
end
