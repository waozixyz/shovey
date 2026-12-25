local device = require("./drafts")
local edit = require("./edit")
local sharing = require("./sharing")
local codec = require("./codec")
local account = require("../profile/account")
local store = { MAX_LEVELS = device.MAX_LEVELS, MAX_ROUTE = device.MAX_ROUTE, name = device.name }
local owner, state, pending, revision, nextPoll, failed
local function request(value) return codec.read(account.levelRecords(codec.encode(value))) end
local function prefix() return "editor/accounts/" .. (owner == "" and "local" or owner) .. "/" end
local function path(id, kind) return prefix() .. id .. (kind or ".json") end
local function persist()
  return state and love.filesystem.createDirectory("editor/accounts") and love.filesystem.createDirectory(string.sub(prefix(), 1, -2)) and love.filesystem.write(prefix() .. "index.json", codec.encode(state))
end
local function loadState()
  local saved = love.filesystem.read(prefix() .. "index.json")
  local value = codec.read(saved)
  if value and value.owner == owner and type(value.catalog) == "table" and type(value.catalog.levels) == "table" and type(value.queue) == "table" and type(value.collections) == "table" then
    for _, item in ipairs(value.catalog.levels) do item.owner = owner end
    for _, item in ipairs(value.collections) do item.owner = owner end
    return value
  end
  if saved and saved ~= "" then failed = "editor_unreadable"; return nil end
  return { owner = owner, catalog = { next = 1, levels = {} }, collections = {}, queue = {}, serial = 0 }
end
local function queued(id)
  for _, item in ipairs(state.queue) do if item.id == id then return item end end
end
local function queue(id, document, deleted)
  local payload = deleted and "{}" or codec.encode(document)
  local previous = love.filesystem.read(path(id, ".queued"))
  local existing = queued(id)
  if previous == payload and ((not existing and not deleted) or (existing and existing.deleted == not not deleted)) then return true end
  if not love.filesystem.write(path(id, ".queued"), payload) then return false end
  state.serial = state.serial + 1
  local item = queued(id)
  if not item then item = { id = id }; state.queue[#state.queue + 1] = item end
  item.deleted, item.serial = not not deleted, state.serial
  return persist()
end
local function newId()
  local answer = request({ operation = "new" })
  return answer and answer.status == "done" and type(answer.id) == "string" and #answer.id == 32 and answer.id or nil
end
local function metadata(draft, source, route)
  return { order = draft.id, format = sharing.FORMAT, edition = "classic", title = draft.name,
    levels = { sharing.level(draft.name, source, route) }, from = draft.from, proof = draft.proof,
    completed = draft.completed, author = draft.author }
end
local function get(id)
  local item = queued(id)
  if item then return not item.deleted and codec.read(love.filesystem.read(path(id, ".queued"))) or nil end
  local answer = request({ operation = "get", kind = "levels", id = id })
  if not answer or answer.status == "busy" then return nil, true end
  return answer.status == "done" and type(answer.document) == "table" and answer.document or nil
end
function store.loadLevel(draft)
  if not state or not draft.record or draft.owner ~= owner or owner ~= account.editorOwner() then return nil end
  if queued(draft.record) then return device.readLevel(love.filesystem.read(path(draft.record, ".level"))) end
  local document = get(draft.record)
  if document and type(document.levels) == "table" and #document.levels == 1 then
    local value = document.levels[1]
    -- Unproven private drafts may have an empty route.
    local route = value.route
    if route == "" then value.route = "0" end
    local source = sharing.board(value)
    value.route = route
    if source and type(route) == "string" and #route <= store.MAX_ROUTE then return source, route end
  end
end
function store.saveLevel(draft, source, route)
  if not state or not draft.record or draft.owner ~= owner or owner ~= account.editorOwner() then return false end
  if not love.filesystem.createDirectory("editor/accounts") or not love.filesystem.createDirectory(string.sub(prefix(), 1, -2)) or
    not love.filesystem.write(path(draft.record, ".level"), "E1\nboard " .. edit.hex(source) .. "\nroute " .. route .. "\n") then return false end
  return queue(draft.record, metadata(draft, source, route))
end
function store.saveIndex(catalog)
  if not state or state.catalog ~= catalog or owner ~= account.editorOwner() then return false end
  for _, draft in ipairs(catalog.levels) do
    local item = queued(draft.record)
    if item and not item.deleted then
      local source, route = device.readLevel(love.filesystem.read(path(draft.record, ".level")))
      if not source or not queue(draft.record, metadata(draft, source, route)) then return false end
    else
      local document = get(draft.record)
      if not document then return false end
      if document.title ~= draft.name or document.from ~= draft.from or document.proof ~= draft.proof or document.completed ~= draft.completed or document.author ~= draft.author then
        local source, route = store.loadLevel(draft)
        if not source or not store.saveLevel(draft, source, route) then return false end
      end
    end
  end
  return persist()
end
function store.add(catalog, from, source)
  if not state or not state.ready or not state.migrated or catalog ~= state.catalog or #catalog.levels >= store.MAX_LEVELS then return nil end
  local record = newId()
  if not record then return nil end
  local draft = { owner = owner, record = record, id = catalog.next, from = from, proof = "-", completed = false, author = "", name = "" }
  catalog.levels[#catalog.levels + 1], catalog.next = draft, catalog.next + 1
  if store.saveLevel(draft, source, "") then return draft end
  table.remove(catalog.levels); catalog.next = draft.id
end
function store.remove(catalog, draft)
  if not state or catalog ~= state.catalog then return false end
  for i, value in ipairs(catalog.levels) do
    if value == draft then
      if not queue(draft.record, nil, true) then return false end
      table.remove(catalog.levels, i)
      for _, collection in ipairs(state.collections) do
        for at = #collection.members, 1, -1 do if collection.members[at] == draft.record then table.remove(collection.members, at) end end
        if not store.saveCollection(collection) then return false end
      end
      return persist()
    end
  end
  return false
end
function store.collections() return state and state.collections or {} end
function store.saveCollection(value)
  if not state or value.owner ~= owner or owner ~= account.editorOwner() then return false end
  return queue(value.record, { format = sharing.FORMAT, edition = "collection", title = value.title, levels = {}, members = value.members,
    publication = value.publication or "", visibility = value.visibility, order = value.order })
end
function store.addCollection(title)
  if not state or not state.ready or not state.migrated or #state.collections >= 64 then return nil end
  local id = newId()
  if not id then return nil end
  local value = { owner = owner, record = id, title = title or "", members = {}, publication = "", visibility = "private", order = #state.collections + 1 }
  state.collections[#state.collections + 1] = value
  if store.saveCollection(value) then return value end
  table.remove(state.collections)
end
function store.removeCollection(value)
  if not state or value.owner ~= owner or owner ~= account.editorOwner() then return false end
  if not queue(value.record, nil, true) then return false end
  for at, item in ipairs(state.collections) do if item == value then table.remove(state.collections, at); return persist() end end
  return false
end
local function reload()
  local answer = request({ operation = "list", kind = "levels", fields = { "format", "edition", "title", "order", "from", "proof", "completed", "author", "campaign" } })
  if not answer or answer.status == "busy" then return false end
  if answer.status ~= "done" or type(answer.records) ~= "table" then failed = "editor_share_unavailable"; return false end
  local catalog, collections, nextId = { next = state.catalog.next, levels = {} }, {}, state.catalog.next
  local ids = {}
  for _, meta in ipairs(answer.records) do
    if meta.format == sharing.FORMAT and not meta.campaign and type(meta.id) == "string" and #meta.id == 32 and not queued(meta.id) then
      if meta.edition == "classic" and #catalog.levels < store.MAX_LEVELS then
        local id = type(meta.order) == "number" and math.max(1, math.floor(meta.order)) or nextId
        if ids[id] then id = nextId end
        ids[id], nextId = true, math.max(nextId, id + 1)
        catalog.levels[#catalog.levels + 1] = { owner = owner, record = meta.id, id = id, from = type(meta.from) == "number" and meta.from or 0,
          proof = (meta.proof == "p" or meta.proof == "s" or meta.proof == "d") and meta.proof or "-", completed = meta.completed == true,
          author = type(meta.author) == "string" and device.name(meta.author, 32) or "", name = type(meta.title) == "string" and device.name(meta.title) or "" }
      elseif meta.edition == "collection" and #collections < 64 then
        local document, busy = get(meta.id)
        if busy then return false end
        if document and type(document.title) == "string" and type(document.members) == "table" and #document.members <= store.MAX_LEVELS then
          collections[#collections + 1] = { owner = owner, record = meta.id, title = device.name(document.title, 80), members = document.members,
            publication = type(document.publication) == "string" and document.publication or "", visibility = document.visibility == "public" and "public" or document.visibility == "friends" and "friends" or "private", order = document.order or 0 }
        end
      end
    end
  end
  for _, draft in ipairs(state.catalog.levels) do if queued(draft.record) and not queued(draft.record).deleted then catalog.levels[#catalog.levels + 1] = draft; nextId = math.max(nextId, draft.id + 1) end end
  for _, collection in ipairs(state.collections) do if queued(collection.record) and not queued(collection.record).deleted then collections[#collections + 1] = collection end end
  table.sort(catalog.levels, function(a, b) return a.id < b.id end)
  table.sort(collections, function(a, b) return a.order < b.order end)
  catalog.next, state.catalog, state.collections, state.ready = nextId, catalog, collections, true
  return persist()
end
-- Two portable u32 limbs reproduce the legacy migration ID exactly.
local function unsigned(value) return value < 0 and value + 4294967296 or value end
local function hashByte(hi, lo, byte, mix)
  lo = unsigned(bit.bxor(lo, byte))
  local product = lo * 435
  hi, lo = (hi * 435 + math.floor(product / 4294967296) + lo * 256) % 4294967296, product % 4294967296
  if mix then hi, lo = unsigned(bit.bxor(hi, bit.rshift(hi, 29))), unsigned(bit.bxor(lo, bit.bor(bit.rshift(lo, 29), bit.lshift(hi, 3)))) end
  return hi, lo
end
function store.migrationId(id, source, route)
  local ah, al, bh, bl = 0xcbf29ce4, 0x84222325, 0x84222325, 0xcbf29ce4
  for _, part in ipairs({ "classic", tostring(id), edit.hex(source), route }) do
    for at = 1, #part do ah, al = hashByte(ah, al, string.byte(part, at)); bh, bl = hashByte(bh, bl, string.byte(part, at), true) end
    ah, al = hashByte(ah, al, 10); bh, bl = hashByte(bh, bl, 10)
  end
  return string.format("%08x%08x%08x%08x", ah, al, bh, bl)
end
local function migrate()
  local marker = love.filesystem.read("editor/entity-moved") or ""
  if marker ~= "" and string.sub(marker, 1, 3) ~= "M1\n" then failed = "editor_unreadable"; return false end
  local moved = {}
  for id in string.gmatch(marker, "classic (%d+)") do moved[tonumber(id)] = true end
  local old = device.load()
  if not old then failed = "editor_unreadable"; return false end
  for _, draft in ipairs(old.levels) do
    if not moved[draft.id] then
      local source, route = device.loadLevel(draft)
      if not source then failed = "editor_unreadable"; return false end
      local record = store.migrationId(draft.id, source, route)
      local found = false
      for _, item in ipairs(state.catalog.levels) do if item.record == record then found = true end end
      if not found and #state.catalog.levels >= store.MAX_LEVELS then failed = "editor_full"; return false end
      if not found then
        local copy = { owner = owner, record = record, id = state.catalog.next, from = draft.from, proof = draft.proof, completed = draft.completed, author = draft.author, name = draft.name }
        state.catalog.next = copy.id + 1
        state.catalog.levels[#state.catalog.levels + 1] = copy
        if not store.saveLevel(copy, source, route) then failed = "shovey_save_failed"; return false end
      end
      -- Browser writes stage asynchronously. Flush the complete private queue
      -- before a marker can hide the original draft on the next launch.
      if not love.filesystem.flush() then return false end
      marker = (marker == "" and "M1\n" or marker) .. "classic " .. draft.id .. "\n"
      if not love.filesystem.write("editor/entity-moved", marker) then failed = "shovey_save_failed"; return false end
    end
  end
  return true
end
function store.load()
  local current = account.editorOwner()
  if current == nil then return { next = 1, levels = {}, pending = true } end
  if current ~= owner then
    owner, pending, revision, nextPoll, failed = current, nil, nil, 0, nil
    state = loadState(); if state then state.ready, state.migrated = false, false end
  end
  return state and state.catalog or { next = 1, levels = {}, pending = true }
end
function store.pump(now)
  local previous = owner
  store.load()
  if not state or owner ~= account.editorOwner() then return false, previous ~= owner end
  if not state.ready or not state.migrated then
    if (state.ready or reload()) and migrate() then state.migrated = true; return true, previous ~= owner end
    return false, previous ~= owner
  end
  if pending then
    local answer = request({ operation = "status", request = pending.request })
    if not answer or answer.status == "pending" then return false, false end
    if answer.status ~= "done" then failed, pending = "shovey_save_failed", nil; return false, false end
    for at, item in ipairs(state.queue) do if item.id == pending.id and item.serial == pending.serial then table.remove(state.queue, at); break end end
    pending = nil
    if not persist() then failed = "shovey_save_failed" end
  end
  local item = state.queue[1]
  if item then
    local document = not item.deleted and codec.read(love.filesystem.read(path(item.id, ".queued"))) or nil
    if not item.deleted and not document then failed = "shovey_save_failed"; return false, false end
    local answer = request({ operation = item.deleted and "delete" or "put", kind = "levels", schema = "entity.levels.v1", id = item.id, document = document })
    if answer and answer.status == "pending" and type(answer.request) == "number" then pending = { id = item.id, serial = item.serial, request = answer.request }
    elseif answer and answer.status == "done" then table.remove(state.queue, 1); persist()
    elseif not answer or answer.status ~= "busy" then failed = "shovey_save_failed" end
    return false, false
  end
  if now >= nextPoll then
    nextPoll = now + 1
    local status = request({ operation = "status" })
    if status and status.status == "done" and status.revision ~= revision then
      -- A busy list or collection read must retry even without a new edit.
      if not reload() then return false, false end
      revision = status.revision
      return true, false
    end
  end
  return false, false
end
function store.ready() return state and state.ready and state.migrated and owner == account.editorOwner() end
function store.error() return failed end
function store.catalog() return state and state.catalog end
function store.export(catalog, name)
  local result = {}
  for _, draft in ipairs(catalog.levels) do
    if draft.proof ~= "-" then
      local source, route = store.loadLevel(draft)
      if source and route ~= "" then result[#result + 1] = sharing.level(name(draft), source, route) end
    end
  end
  return codec.encode({ format = "shovey-edits-1", levels = result }) .. "\n", #result
end
return store
