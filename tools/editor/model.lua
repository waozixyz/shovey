local data = require("../levels/authoring")
local rules = require("../../game/puzzle/rules")
local replay = require("../../game/puzzle/level_replay")
local effects = require("../../game/play/board_effects")
local levelIds = require("../../game/puzzle/levels")
local host = require("./host")
local editor = {}
editor.__index = editor

local classic, approved, secret = "levels/classic.json", "levels/approved.json", "levels/secret.json"
local drafts, waiting = "backup/editor-drafts/", "backup/redesign/stuck.txt"
local places, chest = 175, 178
local empty = data.empty()
local searches = { "greedy", "macro-bfs", "chain", "bfs" }
local function canonical(hex)
  if type(hex) == "string" then hex = string.match(hex, "^%s*(.-)%s*$") end
  local board = data.readBoard(hex)
  return board and data.hex(board)
end
local function flagFile(editor, path, pattern)
  local result = {}
  for value in string.gmatch(editor:read(path) or "", pattern) do
    local place = tonumber(value)
    if place >= 1 and place <= places then result[place] = (result[place] or 0) + 1 end
  end
  return result
end

function editor:new(root, admin, autoPublish)
  local state = setmetatable({ root = root, admin = admin, autoPublish = autoPublish,
    count = admin and places or chest, boards = {}, saved = {}, savedRoutes = {}, originals = {},
    history = {}, redo = {}, jobs = {}, now = 0, editedAt = -2, generation = 0, current = 1 }, self)
  state.pid = assert(string.match(data.read("/proc/self/stat") or "", "^%d+"), "cannot identify this editor process")
  assert(data.mkdir(state:path(drafts)))
  state.focus = flagFile(state, drafts .. "focus.txt", "%d+")
  if not admin then
    local originals = state:read("backup/original/classic-levels.zi") or ""
    for number, hex in string.gmatch(originals, 'number%s*==%s*(%d+)%s*{%s*return%s*"([0-9a-f]+)"') do
      state.originals[tonumber(number)] = canonical(hex)
    end
  end
  state:loadLevels()
  state:loadApprovals()
  return state
end

function editor:path(path) return self.root .. "/" .. path end
function editor:read(path) return data.read(self:path(path)) end
function editor:write(path, text, expected) return data.write(self:path(path), text, expected) end
function editor:remove(path) return os.remove(self:path(path)) end
function editor:document(path) return data.document(self:path(path)) end
function editor:command(command, background)
  command = "cd " .. data.quote(self.root) .. " && " .. command
  if not background then return data.exec(command) end
  local pid = host.spawn(command)
  if pid < 0 then return false end
  self.jobs[#self.jobs + 1] = { pid = pid }
  return true
end

function editor:draft(place, suffix)
  return drafts .. string.format("%03d", place or self.current) .. (suffix or ".hex")
end

function editor:inGame(place) return place <= places and not self.stuck[place] end
function editor:levelNumber(place) return self.numbers[place] or self.levelCount + 1 end
function editor:engineLevel(place) return (place or self.current) == chest and levelIds.CHEST_LEVEL or 1 end
function editor:hex() return self.boards[self.current] end
function editor:placeName(place)
  if place == chest then return "29a" end
  if place == 176 then return "175a" end
  if place == 177 then return "175b" end
  return tostring(place)
end

function editor:slot(place)
  if self.admin then return place end
  if place == chest then return 30 end
  return place >= 30 and place + 1 or place
end

function editor:place(slot)
  slot = (slot - 1) % self.count + 1
  if self.admin then return slot end
  if slot == 30 then return chest end
  return slot > 30 and slot - 1 or slot
end

function editor:nextWaiting()
  for step = 1, places do
    local place = (self.current - 1 + step) % places + 1
    if not self:inGame(place) then return place end
  end
  return self.current
end

function editor:loadLevels()
  local private, privateText = self:document(classic)
  local live, liveText = self:document(approved)
  self.privateText, self.liveText = privateText, liveText
  assert(not privateText or (private and type(private.levels) == "table"), "levels/classic.json could not be read")
  local source = private or live
  assert(source and type(source.levels) == "table", "Classic campaign could not be read")
  self.stuck = flagFile(self, waiting, "classic (%d+)")
  local unlinked = flagFile(self, drafts .. "unlinked.txt", "before (%d+)")
  self.levelCount = #source.levels
  local expected = places
  for place = 1, places do expected = expected - (self.stuck[place] and 1 or 0) + (unlinked[place] or 0) end
  self.mappingOK = private ~= nil and expected == self.levelCount
  if expected ~= self.levelCount then
    local totalUnlinked = 0
    for _, count in pairs(unlinked) do totalUnlinked = totalUnlinked + count end
    for place = 1, places do self.stuck[place] = place > self.levelCount - totalUnlinked end
  end
  local number = 1
  self.numbers = {}
  for place = 1, places do
    number = number + (unlinked[place] or 0)
    self.numbers[place] = number
    local hex, route
    if self:inGame(place) then
      hex, route = data.entry(source.levels[number], true)
      number = number + 1
    end
    self.saved[place] = canonical(hex) or self.originals[place] or empty
    self.savedRoutes[place] = route
  end
  if not self.admin then
    self.chestRaw = nil
    local beaches = self:document(secret)
    for side = 1, 2 do
      local hex, route = data.entry(beaches and beaches.levels and beaches.levels[side], true)
      self.saved[places + side], self.savedRoutes[places + side] = canonical(hex) or empty, route
    end
    for _, entry in ipairs(live and live.hidden_levels or {}) do
      if entry.name == "29a" then self.chestRaw, self.savedRoutes[chest] = data.entry(entry, true) end
    end
    self.saved[chest] = canonical(self.chestRaw) or empty
  end
  for place = 1, self.count do self:restoreDraft(place) end
end

function editor:restoreDraft(place)
  self.boards[place] = canonical(self:read(self:draft(place))) or self.saved[place]
end

function editor:cancelCheck()
  if self.check and self.check.state == "running" and not self.check.cancelled then
    self:write(self.check.folder .. "/cancel", "1")
    self.check.cancelled = true
    self.retiredChecks = self.retiredChecks or {}
    self.retiredChecks[#self.retiredChecks + 1] = self.check.folder
  end
end

function editor:open(place)
  self:cancelCheck()
  if self.pending then self:loadLevels() end
  self.current = (place - 1) % self.count + 1
  self.play, self.watch, self.check, self.route, self.pending, self.saveFailed = nil, nil, nil, nil, false, nil
  self.diff, self.actionMessage, self.history, self.redo, self.pendingApproval = false, nil, {}, {}, nil
  self:restoreDraft(self.current)
  self.resetHex = self:hex()
  self:write(drafts .. "place", tostring(self.current))
  self.wantCheck, self.editedAt = true, self.now - 2
  if not self:restoreRoute() then
    local record = self:read(self:draft(nil, ".check")) or ""
    local board, status, fingerprint = string.match(record, "^([^\n]+)\n([34])\n(.*)$")
    if board == self:hex() and fingerprint == self:fingerprint() then
      self.check = { state = status == "3" and "none" or "invalid", hex = board }
      self.wantCheck = false
    end
  end
end

function editor:fingerprint()
  local pipe = io.popen("sha256sum " .. data.quote(self:path("build/shovey-solve-classic")), "r")
  if not pipe then return "unavailable" end
  local hash = string.match(pipe:read("*a") or "", "^[0-9a-f]+")
  pipe:close()
  return hash or "unavailable"
end
function editor:attempt()
  local board, route = string.match(self:read(self:draft(nil, ".attempt")) or "", "^([^\n]+)\n(.*)$")
  if board == self:hex() and data.validRoute(route) then return route end
end

function editor:writeAttempt()
  self:write(self:draft(nil, ".attempt"), self:hex() .. "\n" .. self.playRoute)
end

function editor:proven() return self.route and self.routeHex == self:hex() end
function editor:accept(route, quiet)
  self:cancelCheck()
  local hex = self:hex()
  self.wantCheck = false
  self.check = { state = "won", hex = hex }
  self.route, self.routeHex = route, hex
  if quiet then return end
  local proof = self:draft(nil, ".proof")
  local record = hex .. "\n" .. route
  local lines, seen = {}, {}
  local function keep(board, moves)
    if board and #board == 1440 and data.validRoute(moves) and not seen[board .. moves] and #lines < 16 then
      lines[#lines + 1] = board
      lines[#lines + 1] = moves
      seen[board .. moves] = true
    end
  end
  keep(hex, route)
  keep(string.match(self:read(proof) or "", "^([^\n]+)\n(.*)$"))
  for board, moves in string.gmatch(self:read(self:draft(nil, ".routes")) or "", "([^\n]+)\n([^\n]+)\n") do
    keep(board, moves)
  end
  self:write(self:draft(nil, ".routes"), table.concat(lines, "\n") .. "\n")
  self:write(proof, record)
end

function editor:continuation(route, prefix)
  if string.sub(route, 1, #prefix) == prefix then return route end
  local current = self.play or data.run(self:hex(), self:engineLevel(), prefix)
  local game = data.game(self:hex(), self:engineLevel())
  if not current or not game then return nil end
  for at = 0, #route - 1 do
    if data.sameGame(game, current) then
      local combined = prefix .. string.sub(route, at + 1)
      if data.wins(self:hex(), self:engineLevel(), combined) then return combined end
    end
    if game.won or game.lost then break end
    replay.action(game, string.sub(route, at + 1, at + 1))
  end
end

function editor:restoreRoute(prefix)
  local hex, level = self:hex(), self:engineLevel()
  local previous, route = string.match(self:read(self:draft(nil, ".proof")) or "", "^([^\n]+)\n(.*)$")
  local options, closest, distance = {}, nil, math.huge
  if data.validRoute(route) then options[#options + 1] = route end
  for board, moves in string.gmatch(self:read(self:draft(nil, ".routes")) or "", "([^\n]+)\n([^\n]+)") do
    if #board == 1440 and data.validRoute(moves) then
      options[#options + 1] = moves
      local changes = 0
      for at = 1, #hex do if string.byte(hex, at) ~= string.byte(board, at) then changes = changes + 1 end end
      if changes < distance then closest, distance = moves, changes end
    end
  end
  local saved = self.savedRoutes[self.current]
  if data.validRoute(saved) then options[#options + 1] = saved end
  local seen = {}
  for _, moves in ipairs(options) do
    if not seen[moves] and data.wins(hex, level, moves) then
      local found = not prefix and moves or self:continuation(moves, prefix)
      if found then
        self:accept(found, not prefix and hex == self.saved[self.current] and (moves == saved or previous == hex))
        return true
      end
    end
    seen[moves] = true
  end
  return false, closest or (data.validRoute(route) and route or nil)
end

function editor:rememberStatus()
  local check = self.check
  if check and check.hex == self:hex() then
    self:write(self:draft(nil, ".check"), check.hex .. "\n" .. (check.state == "invalid" and "4" or "3") .. "\n" .. self:fingerprint())
  end
end

function editor:startCheck()
  if self.check and self.check.state == "running" and self.check.hex == self:hex() and
    (not self.play or self.check.prefix == self.playRoute) then return end
  self:cancelCheck()
  self.wantCheck = false
  local live = self.play and not self.watch and #self.playRoute > 0
  local prefix = live and self.playRoute or nil
  if not live and self:proven() then return end
  local restored, closest = self:restoreRoute(prefix)
  if restored then return end
  local attempt = not live and self:attempt() or nil
  prefix = prefix or attempt or closest or ""
  local hex = self:hex()
  local players = 0
  for cell in string.gmatch(string.sub(hex, 1, 480), "..") do if cell == "0a" then players = players + 1 end end
  if players ~= 1 or not data.game(hex, self:engineLevel()) then
    self.check = { state = "invalid", hex = hex }
    self:rememberStatus()
    return
  end
  self.generation = self.generation + 1
  local folder = "build/editor/check-" .. self.pid .. "-" .. self.generation
  local request = table.concat({ hex, prefix, tostring(self:engineLevel()), "120", (live or attempt) and "live" or "repair", "" }, "\n")
  if not data.mkdir(self:path(folder)) or not self:write(folder .. "/request", request) or
    not self:command("python3 scripts/editor_check.py " .. data.quote(folder), true) then
    self.check = { state = "error", hex = hex }
    return
  end
  self.check = { state = "running", hex = hex, folder = folder, started = self.now,
    prefix = prefix, live = live, done = {} }
end

function editor:pollCheck()
  for index = #(self.retiredChecks or {}), 1, -1 do
    local folder = self.retiredChecks[index]
    if self:read(folder .. "/finished") then
      self:command("rm -r -- " .. data.quote(folder))
      table.remove(self.retiredChecks, index)
    end
  end
  local check = self.check
  if not check or check.state ~= "running" then return end
  local complete = true
  for _, name in ipairs(searches) do
    if not check.done[name] then
      local result = self:read(check.folder .. "/" .. name .. ".out")
      check.done[name] = result ~= nil
      if result and string.find(result, '"solved":true', 1, true) then
        local route = string.match("\n" .. result .. "\n", "\n([0123ft]+)\n")
        if data.wins(check.hex, self:engineLevel(), route) then
          local follow = self.play and not self.watch and not self.play.won and self.playRoute ~= check.prefix
          self:accept(route)
          self.wantCheck = follow
          return
        end
      end
    end
    complete = complete and check.done[name]
  end
  if complete or self:read(check.folder .. "/finished") or self.now - check.started > 125 then
    self:cancelCheck()
    check.state = self:proven() and "won" or "none"
    if not check.live and check.state == "none" then self:rememberStatus() end
  end
end

function editor:remember()
  self.history[#self.history + 1] = self:hex()
  if #self.history > 64 then table.remove(self.history, 1) end
  self.redo = {}
end

function editor:edited(hex)
  self:cancelCheck()
  self.boards[self.current], self.check, self.saveFailed, self.pendingApproval = hex, nil, nil, nil
  self.wantCheck, self.editedAt = true, self.now
  if not self:write(self:draft(), hex) then self.actionMessage = "Draft could not be written." end
end

function editor:historyStep(redo)
  local from, to = self.history, self.redo
  if redo then from, to = to, from end
  local hex = table.remove(from)
  if hex then
    to[#to + 1] = self:hex()
    self:edited(hex)
  end
end

function editor:reset()
  local target = self.originals[self.current] or self.resetHex
  if self:hex() ~= target then self:remember(); self:edited(target) end
end

function editor:paint(at, brush, tab, first)
  local board = data.readBoard(self:hex())
  local ground, tiles, decorations = board.ground, board.tiles, board.decorations
  if brush >= 512 then
    local kind = brush - 512
    if not rules.ShoveyDecoration(kind) or decorations[at] == kind then return false end
    if rules.ShoveyBlockingDecoration(kind) then
      if ground[at] ~= 0 then return false end
      local tile = tiles[at]
      if tile == 12 or rules.ShoveyMossColor(tile) >= 0 or rules.ShoveyDrop(tile) or rules.ShoveySolidDecor(tile) then tiles[at] = 0 end
    end
    decorations[at] = kind
  elseif tab == 1 or brush >= 256 then
    local tile = brush >= 256 and brush - 256 or 0
    if rules.ShoveyDrop(tile) then
      tiles[at], ground[at], decorations[at] = tile, 0, 0
    elseif rules.ShoveyTile(tile) and (not rules.ShoveyFish(ground[at]) or tile == 64) then
      tiles[at] = tile
    end
  elseif brush == 0 then
    ground[at], decorations[at] = 0, 0
  elseif not rules.ShoveyBlockingDecoration(decorations[at]) then
    local tile = tiles[at]
    if rules.ShoveyFish(brush) then
      tiles[at] = 64
    elseif brush ~= 71 and not ((rules.ShoveyClosedDoor(brush) or rules.ShoveyOpenDoor(brush)) and rules.ShoveyWallFloor(tile) >= 0)
      and (tile == 12 or rules.ShoveyMossColor(tile) >= 0 or rules.ShoveySolidDecor(tile)) then
      tiles[at] = 0
    end
    if brush == 10 then
      for cell = 0, 239 do if ground[cell] == 10 then ground[cell] = 0 end end
    end
    ground[at] = brush
  end
  local hex = data.hex(board)
  if hex == self:hex() then return false end
  if first then self:remember() end
  self:edited(hex)
  return true
end

function editor:pick(at, tab)
  local board = data.readBoard(self:hex())
  if tab == 1 then return board.tiles[at] + 256 end
  if board.ground[at] == 0 and board.decorations[at] ~= 0 then return board.decorations[at] + 512 end
  return board.ground[at]
end

function editor:startPlay(resume, watch)
  self.playEffects = nil
  local moves = resume and self:attempt() or ""
  self.play = data.run(self:hex(), self:engineLevel(), moves)
  if not self.play then self.actionMessage = "The board needs Shovey and valid tiles."; return end
  self.playRoute, self.watch, self.playAt = moves, watch and self.route or nil, self.now
  self.watchAt = 1
  if not watch then self:writeAttempt() end
end

function editor:stopPlay()
  self.play, self.watch, self.playEffects = nil, nil, nil
  self.pollAt = 0
  if self.check and self.check.live and not self:proven() then
    self:cancelCheck()
    self.check, self.wantCheck = nil, true
  end
end

function editor:playAct(action)
  local game = self.play
  if not game or game.won or game.lost or #self.playRoute >= data.routeLimit then return end
  local before = rules.ShoveyCopy(game)
  local accepted = replay.action(game, action)
  if action == "t" and not accepted then return end
  self.playEffects = effects.record(self.playEffects, before, game, self.now)
  self.playRoute = self.playRoute .. action
  if self.watch then return end
  self:writeAttempt()
  if game.won then
    self:accept(self.playRoute)
  elseif action ~= "t" and not game.lost then
    self.wantCheck, self.editedAt = true, self.now
  end
end

function editor:loadApprovals()
  self.approved, self.published, self.publication = {}, {}, {}
  local campaign = self:document(approved)
  for _, entry in ipairs(campaign and campaign.levels or {}) do
    local hex = data.entry(entry, true)
    self.approved[entry.number] = canonical(hex)
  end
  self.serverConfigured = self:read("backup/editor-publish.json") ~= nil
  local server = self:document(drafts .. "server-campaign.json")
  self.serverVerified = server and server.status == "verified" and type(server.boards) == "table" or false
  for place = 1, places do
    if place ~= self.current then self:restoreDraft(place) end
    local localApproval = canonical(self:read(self:draft(place, ".approved")))
    if localApproval then self.approved[place] = localApproval end
    if self.serverVerified then
      self.published[place] = self:inGame(place) and canonical(server.boards[self:levelNumber(place)]) or nil
    elseif not self.serverConfigured then
      self.published[place] = canonical(self:read(self:draft(place, ".published")))
    end
    self.publication[place] = self:document(self:draft(place, ".publication"))
  end
end

function editor:save()
  if not self:proven() or self.pending then return false end
  local hex = self:hex()
  if self.saved[self.current] == hex and self:inGame(self.current) then return true end
  if self.saveFailed == hex then return false end
  local output = os.tmpname()
  local command = "python3 scripts/editor_store.py save --root " .. data.quote(self.root) ..
    " --place " .. self.current .. " --board " .. data.quote(hex) .. " --route " .. data.quote(self.route) ..
    " --count " .. self.levelCount .. " --number " .. self:levelNumber(self.current) ..
    " --expected " .. data.quote(self.saved[self.current]) .. " --output " .. data.quote(output) ..
    (self.admin and " --admin" or "")
  local ok = self:command(command)
  local result = data.document(output)
  os.remove(output)
  if not ok or not result or result.error then
    self.actionMessage = result and result.error or "Save failed"
    self.saveFailed = hex
    return false
  end
  self.saved[self.current], self.savedRoutes[self.current] = hex, self.route
  self.stuck[self.current], self.savedApprovalReady = nil, true
  self:loadLevels()
  self.actionMessage = "Saved"
  return true
end

function editor:approvalBoard()
  if self:proven() then return self:hex(), self.route end
  local hex, route = self.saved[self.current], self.savedRoutes[self.current]
  if data.wins(hex, self:engineLevel(), route) then return hex, route end
end

function editor:differenceAt(at, place)
  place = place or self.current
  local published = self.published[place]
  if not published or (self.serverConfigured and not self.serverVerified) then return false end
  local own = place == self.current and self:hex() or self.boards[place]
  if not own then return false end
  for layer = 0, 2 do
    local offset = layer * 480 + at * 2 + 1
    if string.sub(own, offset, offset + 1) ~= string.sub(published, offset, offset + 1) then return true end
  end
  return false
end

function editor:differenceCount(place)
  local count = 0
  for at = 0, 239 do if self:differenceAt(at, place) then count = count + 1 end end
  return count
end

function editor:needsUpdate()
  return self.published[self.current] ~= nil and self.published[self.current] ~= self:hex()
end

function editor:actionBusy()
  if self.actionJob and (self.actionJob.action ~= "approve" or self.actionJob.place == self.current) then return true end
  for _, job in ipairs(self.backgroundActions or {}) do if job.place == self.current then return true end end
  return false
end

function editor:updateAvailable()
  if self.play or self:actionBusy() or self.current > places or not self:needsUpdate() then return false end
  local publication = self.publication[self.current]
  return not (publication and publication.board == self:hex() and publication.state == "publishing")
end

function editor:approvalAvailable()
  if self.play or self:actionBusy() or self.current > places then return false end
  local hex = self:approvalBoard()
  return hex ~= nil and self.published[self.current] ~= hex
end

function editor:action(action)
  if self:actionBusy() or self.play then return end
  if action ~= "server" and self.current > places then return end
  if action == "update" then
    if not self:updateAvailable() then return end
    if not self:proven() then self:restoreRoute() end
    if not self:proven() then
      self.pendingApproval = self:hex()
      self:startCheck()
      return
    end
    action = "approve"
  end
  local actionHex, actionRoute = self:hex(), self:proven() and self.route or ""
  if action == "approve" then
    if not self:approvalAvailable() then return end
    actionHex, actionRoute = self:approvalBoard()
    if not actionHex or (self:proven() and not self:save()) then
      self.actionMessage = "Find a winning route first"
      self.wantCheck = true
      return
    end
  end
  if string.sub(action, 1, 3) == "glm" or action == "fix" then
    for _, suffix in ipairs({ ".glm-result", ".glm-proof", ".glm-status" }) do self:remove(self:draft(nil, suffix)) end
  end
  if self.actionJob then
    self.backgroundActions = self.backgroundActions or {}
    self.backgroundActions[#self.backgroundActions + 1] = self.actionJob
    self.actionJob = nil
  end
  local output = os.tmpname()
  local command = "cd " .. data.quote(self.root) .. " && python3 scripts/editor_store.py action --root " .. data.quote(self.root) ..
    " --name " .. data.quote(action) .. " --place " .. self.current .. " --board " .. data.quote(actionHex) ..
    " --route " .. data.quote(actionRoute) .. " --output " .. data.quote(output) ..
    (self.admin and " --admin" or "")
  local pid = host.spawn(command)
  if pid < 0 then os.remove(output); self.actionMessage = "Action could not start"; return end
  self.actionJob = { pid = pid, output = output, place = self.current, hex = actionHex, action = action }
  self.actionMessage = action == "server" and "Checking server…" or "Working…"
end

local function prettifyOnly(before, after)
  local function floor(kind) return kind == 0 or kind == 60 or kind == 61 or kind == 77 or kind == 78 or (kind >= 99 and kind <= 103) end
  local function wall(kind) return kind == 12 or (kind >= 95 and kind <= 98) end
  local function decoration(kind) return kind == 0 or (kind >= 57 and kind <= 59) end
  local old, next = data.readBoard(before), data.readBoard(after)
  for at = 0, 239 do
    if old.ground[at] ~= next.ground[at] then return false end
    local a, b = old.tiles[at], next.tiles[at]
    if a ~= b and not ((floor(a) and floor(b)) or (wall(a) and wall(b))) then return false end
    a, b = old.decorations[at], next.decorations[at]
    if a ~= b and not (decoration(a) and decoration(b)) then return false end
  end
  return true
end

function editor:pollJobs()
  for index = #(self.backgroundActions or {}), 1, -1 do
    local job = self.backgroundActions[index]
    local status = host.poll(job.pid)
    if status ~= -1 then
      local result = data.document(job.output)
      os.remove(job.output)
      table.remove(self.backgroundActions, index)
      if status ~= 0 or not result or result.error then
        self.actionMessage = "Classic " .. self:placeName(job.place) .. ": " .. (result and result.error or "Action failed")
      end
      self:loadApprovals()
    end
  end
  for index = #self.jobs, 1, -1 do
    if host.poll(self.jobs[index].pid) ~= -1 then table.remove(self.jobs, index) end
  end
  local job = self.actionJob
  local status = job and host.poll(job.pid) or -1
  if job and status ~= -1 then
    local result = data.document(job.output)
    os.remove(job.output)
    self.actionJob = nil
    self.actionMessage = result and result.error or (status == 0 and result and "Done" or "Action failed")
    if status == 0 and result and not result.error then
      self:loadApprovals()
      if string.sub(job.action, 1, 3) == "glm" or job.action == "fix" then
        local proposal = canonical(self:read(self:draft(job.place, ".glm-result")))
        if not self.play and self.current == job.place and self:hex() == job.hex and proposal then
          local proof = self:read(self:draft(job.place, ".glm-proof")) or ""
          local proofBoard, moves = string.match(proof, "^([^\n]+)\n(.*)$")
          local cosmetic = job.action == "glm-prettify" and prettifyOnly(job.hex, proposal)
          if (job.action ~= "glm-prettify" or cosmetic) and proofBoard == proposal and data.wins(proposal, self:engineLevel(), moves) then
            self:remember(); self:edited(proposal); self:accept(moves)
            self.actionMessage = job.action == "fix" and "Repair applied" or "Variation applied"
          elseif cosmetic then
            local previous = self.check and self.check.state
            self:remember(); self:edited(proposal)
            if previous == "none" or previous == "invalid" then
              self.check, self.wantCheck = { state = previous, hex = proposal }, false
              self:rememberStatus()
            end
            self.actionMessage = "Prettify applied"
          else self.actionMessage = "Variation failed its route check. Retry." end
        else self.actionMessage = "Level changed. Run GLM again." end
        self:remove(self:draft(job.place, ".glm-result"))
      end
    end
  end
end

function editor:update(dt)
  self.now = self.now + dt
  self:pollJobs()
  self:pollCheck()
  if self.watch and self.play and self.now - self.playAt >= 0.12 then
    if self.watchAt <= #self.watch then
      self:playAct(string.sub(self.watch, self.watchAt, self.watchAt))
      self.watchAt = self.watchAt + 1
      self.playAt = self.now
    end
  elseif self.play and self.now - self.playAt >= 1 then
    self:playAct("t")
    self.playAt = self.now
  end
  if self.wantCheck and not self.stroke and self.now - self.editedAt > 0.7 then self:startCheck() end
  if self:proven() and self.saved[self.current] ~= self:hex() then self:save() end
  if self.pendingApproval == self:hex() and self:proven() and not self.actionJob and self:save() then
    self.pendingApproval = nil
    self:action("approve")
  end
  if self.autoPublish and not self.play and not self.actionJob and self:proven() and self.current <= places and
    self.published[self.current] and self.approved[self.current] ~= self:hex() and
    (not self.serverConfigured or self.serverVerified) then self:action("approve") end
  if self.now >= (self.pollAt or 0) then
    self.pollAt = self.now + 2
    local changed = self:read(classic) ~= self.privateText or self:read(approved) ~= self.liveText
    local draft = canonical(self:read(self:draft()))
    local draftChanged = draft and draft ~= self:hex()
    if (changed or draftChanged) and (self.play or self.stroke or self:hex() ~= self.saved[self.current]) then
      self.pending = true
    elseif changed then
      self:loadLevels()
      self:open(self.current)
    elseif draftChanged then
      self:open(self.current)
    end
    self:loadApprovals()
    local job = self.actionJob
    if job and (string.sub(job.action, 1, 3) == "glm" or job.action == "fix") then
      self.actionMessage = self:read(self:draft(job.place, ".glm-status")) or self.actionMessage
    end
  end
end

function editor:close()
  self:cancelCheck()
  for _, job in ipairs(self.jobs) do host.wait(job.pid) end
  for _, folder in ipairs(self.retiredChecks or {}) do self:command("rm -r -- " .. data.quote(folder)) end
  if self.actionJob then
    host.wait(self.actionJob.pid)
    os.remove(self.actionJob.output)
  end
  for _, job in ipairs(self.backgroundActions or {}) do host.wait(job.pid); os.remove(job.output) end
end

function editor:undoPlay()
  if self.watch or not self.play then return end
  self.playRoute = string.gsub(self.playRoute, "[0123f]t*$", "")
  self.playRoute = string.gsub(self.playRoute, "^t+$", "")
  self.play = data.run(self:hex(), self:engineLevel(), self.playRoute)
  self.playEffects = nil
  self:writeAttempt()
  self.wantCheck, self.editedAt = true, self.now
end

return editor
