local drafts = require("./account_drafts")
local sharing = require("./sharing")
local codec = require("./codec")
local account = require("../profile/account")
local field = require("./field")
local widget = require("./field_view")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local public = {}
local start
local function state(view) return view.editor and view.editor.public end
local function button(view, x, y, width, label, action, selected)
  theme.box(x, y, width, 42, selected and theme.selected or theme.base, theme.border, 8)
  theme.text(label, x + 6, y, width - 12, 42, 15, "center", selected and theme.selectedText or nil, true)
  if action then theme.hit(view, x, y, width, 42, action, 8, label) end
end
local function status(value, key) value.status = key end
local function blur(value) value.focus = nil; love.keyboard.setTextInput(false) end
local function titleField(value, collection)
  value.collection, value.title = collection.record, field.new(collection.title, 80)
  value.deleteArmed, value.composition = nil, nil
end
local function selected(value)
  for _, collection in ipairs(drafts.collections()) do if collection.record == value.collection then return collection end end
end
function public.open(view, page)
  local value = state(view)
  if not value or value.owner ~= account.editorOwner() then
    value = { owner = account.editorOwner(), query = field.new("", 80), results = {} }
    view.editor.public = value
  end
  blur(value)
  view:open("editor_" .. page)
  if page == "explore" and not value.work and not value.verify then
    start(view, "find", { operation = "find", format = sharing.FORMAT, query = sharing.trim(value.query.text) })
  end
end
start = function(view, operation, request)
  local value = state(view)
  if value.work or value.verify then status(value, "editor_busy"); return end
  blur(value)
  local work, error = sharing.start(request, account.editorOwner())
  if work then local collection = selected(value); work.collection = collection and collection.record; work.deleting = value.deleting end
  value.deleting = nil
  value.work, value.operation, value.status = work, operation, error or "editor_share_waiting"
end
local function publication(meta)
  return type(meta) == "table" and type(meta.id) == "string" and #meta.id >= 1 and #meta.id <= 64 and not string.find(meta.id, "[^%w_-]") and
    meta.format == sharing.FORMAT and type(meta.title) == "string" and #meta.title <= 160 and
    (meta.visibility == "public" or meta.visibility == "friends" or meta.visibility == "private") and
    type(meta.author) == "table" and type(meta.author.alias) == "string" and type(meta.author.public_id) == "string"
end
local function fetch(view, meta)
  local value = state(view)
  value.fetched = meta
  start(view, "fetch", { operation = "fetch", id = meta.id })
end
local function collectionDocument(view, collection)
  local value, levels = state(view), {}
  if value.work or value.verify then status(value, "editor_busy"); return end
  for _, member in ipairs(collection.members) do
    for _, draft in ipairs(view.editor.catalog.levels) do
      if draft.record == member and draft.proof ~= "-" then
        local board, route = drafts.loadLevel(draft)
        if board and route ~= "" then levels[#levels + 1] = sharing.level(draft.name, board, route) end
      end
    end
  end
  if #levels == 0 then status(value, "editor_publish_none"); return end
  if sharing.trim(collection.title) == "" then status(value, "editor_title_needed"); return end
  local document = sharing.document(collection.title, levels)
  if not document then status(value, "editor_too_large"); return end
  return document
end
local function preparePublish(view, collection)
  local document = collectionDocument(view, collection)
  if not document then return end
  start(view, "publish", { operation = "publish", format = sharing.FORMAT, title = collection.title, visibility = collection.visibility, document = document, id = collection.publication ~= "" and collection.publication or nil })
end
local function beginVerify(view, document, author)
  local value = state(view)
  local work = sharing.verify(document, account.editorOwner(), author)
  if not work then status(value, "editor_share_invalid"); return end
  value.verify, value.imported, value.status = work, nil, "editor_verifying"
end
local function saveImported(view, level, board, author)
  local value = state(view)
  if #view.editor.catalog.levels >= drafts.MAX_LEVELS then return "refused" end
  local draft = drafts.add(view.editor.catalog, 0, board)
  if not draft then return false end
  draft.name, draft.author, draft.proof = level.name, drafts.name(author, 32), "d"
  if not drafts.saveLevel(draft, board, level.route) or not drafts.saveIndex(view.editor.catalog) then return false end
  if not value.imported then value.imported = drafts.addCollection(value.verify.document.title) end
  if not value.imported then return false end
  value.imported.members[#value.imported.members + 1] = draft.record
  return drafts.saveCollection(value.imported)
end
function public.pump(view)
  local value = state(view)
  if not value then return end
  if value.owner ~= account.editorOwner() then
    view.editor.public = nil; love.keyboard.setTextInput(false)
    return
  end
  if value.work and sharing.poll(value.work, view.now, account.publications, account.editorOwner) then
    local work, operation = value.work, value.operation
    value.work = nil
    if work.error then
      if operation == "inspect" and work.reason == "not-found" then
        for _, item in ipairs(drafts.collections()) do
          if item.record == work.collection then
            item.publication = ""
            status(value, drafts.saveCollection(item) and "editor_unpublished" or "shovey_save_failed")
            return
          end
        end
      end
      status(value, work.error); return
    end
    local answer = work.answer
    local target
    for _, item in ipairs(drafts.collections()) do if item.record == work.collection then target = item end end
    if operation == "find" then
      if type(answer.publications) ~= "table" then status(value, "editor_share_failed"); return end
      value.results = {}
      for _, meta in ipairs(answer.publications) do
        if #value.results >= sharing.RESULTS then break end
        if publication(meta) then value.results[#value.results + 1] = meta end
      end
      status(value, #value.results > 0 and "editor_found" or "editor_found_none")
    elseif operation == "inspect" then
      if not target or not publication(answer.publication) or answer.publication.id ~= target.publication or answer.publication.author.public_id ~= value.owner then status(value, "editor_share_invalid"); return end
      target.visibility = answer.publication.visibility
      if not drafts.saveCollection(target) then status(value, "shovey_save_failed") else value.status = nil end
    elseif operation == "fetch" then
      if not publication(answer.publication) or type(answer.document) ~= "table" then status(value, "editor_share_invalid"); return end
      beginVerify(view, answer.document, answer.publication.author.alias)
    elseif operation == "publish" then
      local collection = target
      if not collection or not publication(answer.publication) then status(value, "editor_share_failed"); return end
      collection.publication, collection.visibility = answer.publication.id, answer.publication.visibility
      status(value, drafts.saveCollection(collection) and "editor_published" or "shovey_save_failed")
    elseif operation == "unpublish" then
      local collection = target
      if not collection or (answer.deleted ~= true and answer.deleted ~= collection.publication) then status(value, "editor_share_failed"); return end
      collection.publication = ""
      status(value, drafts.saveCollection(collection) and "editor_unpublished" or "shovey_save_failed")
      if work.deleting then
        if drafts.removeCollection(collection) then value.collection = nil; status(value, "editor_collection_deleted") end
        value.deleting = nil
      end
    end
  end
  if value.verify then
    local work = value.verify
    if sharing.step(work, function(level, board, author) return saveImported(view, level, board, author) end, account.editorOwner) then
      value.verify = nil
      value.added, value.refused = work.added, work.refused
      status(value, work.error or "editor_imported")
      if value.imported then titleField(value, value.imported) end
    end
  end
end
local function notice(view, value, y)
  local message = text(value.status or "")
  local added = value.verify and value.verify.added or value.added or 0
  message = string.gsub(message, "{n}", tostring(added))
  message = string.gsub(message, "{s}", value.refused and value.refused > 0 and string.gsub(text("editor_refused"), "{n}", tostring(value.refused)) or "")
  theme.text(message, 16, y, view.width - 32, 48, 14, "left")
end
local function header(view, label)
  theme.header(view, 56, text(label), function()
    local value = state(view)
    if value then blur(value) end
    view:back()
  end)
end
function public.collections(view)
  local value = state(view)
  if not value then public.open(view, "collections"); return end
  header(view, "editor_publish")
  if not drafts.ready() then notice(view, { status = drafts.error() or "editor_share_waiting" }, 64); return end
  local width, height = view.width, view.height
  local collection = selected(value)
  if not collection then
    button(view, 16, 64, width - 32, text("editor_new_collection"), function()
      local created = drafts.addCollection(text("editor_new_collection"))
      if created then titleField(value, created) else status(value, "shovey_save_failed") end
    end)
    view.scrollMax = math.max(0, #drafts.collections() * 52 - (height - 174))
    theme.scrollClip(view, 16, 116, width - 32, height - 174)
    for index, item in ipairs(drafts.collections()) do
      button(view, 16, 116 + (index - 1) * 52 - view.scroll, width - 32, item.title, function()
        titleField(value, item); view.scroll = 0
        if item.publication ~= "" then start(view, "inspect", { operation = "fetch", id = item.publication }) end
      end)
    end
    theme.unclip(view); notice(view, value, height - 54)
    return
  end
  button(view, 16, 62, 90, text("editor_back"), function() blur(value); value.collection = nil; view.scroll = 0 end)
  if not value.focus then value.title = field.new(collection.title, 80) end
  widget.draw(view, value.title, 114, 62, width - 130, 42, text("editor_collection_title"), value.focus == "title", function() value.focus = "title"; love.keyboard.setTextInput(true) end)
  local third = (width - 44) / 3
  for index, visibility in ipairs({ "private", "friends", "public" }) do
    button(view, 16 + (index - 1) * (third + 6), 112, third, text("editor_" .. visibility), function()
      if value.work then status(value, "editor_busy"); return end
      collection.visibility = visibility
      if not drafts.saveCollection(collection) then status(value, "shovey_save_failed") end
    end, collection.visibility == visibility)
  end
  local half = (width - 38) / 2
  button(view, 16, 162, half, text(collection.publication == "" and "editor_publish_now" or "editor_publish_again"), function() preparePublish(view, collection) end)
  button(view, 22 + half, 162, half, text("editor_unpublish"), collection.publication ~= "" and function() start(view, "unpublish", { operation = "unpublish", id = collection.publication }) end or nil)
  theme.text(text("editor_publish_levels"), 16, 208, width - 156, 42, 16, "left")
  button(view, width - 128, 208, 112, text("editor_copy"), function()
    local document = collectionDocument(view, collection)
    if document then
      love.system.setClipboardText(codec.encode(document)); status(value, "editor_copied_text")
    end
  end)
  local count = 0
  for _, draft in ipairs(view.editor.catalog.levels) do if draft.proof ~= "-" then count = count + 1 end end
  view.scrollMax = math.max(0, count * 48 - (height - 356))
  theme.scrollClip(view, 16, 254, width - 32, math.max(0, height - 356))
  local at = 0
  for _, draft in ipairs(view.editor.catalog.levels) do
    if draft.proof ~= "-" then
      local included = false
      for _, member in ipairs(collection.members) do if member == draft.record then included = true end end
      button(view, 16, 254 + at * 48 - view.scroll, width - 32, (included and "✓ " or "□ ") .. (draft.name ~= "" and draft.name or tostring(draft.id)), function()
        if value.work then status(value, "editor_busy"); return end
        if included then for i, member in ipairs(collection.members) do if member == draft.record then table.remove(collection.members, i); break end end
        elseif #collection.members < drafts.MAX_LEVELS then collection.members[#collection.members + 1] = draft.record end
        if not drafts.saveCollection(collection) then status(value, "shovey_save_failed") end
      end, included)
      at = at + 1
    end
  end
  theme.unclip(view)
  button(view, 16, height - 98, width - 32, text(value.deleteArmed and "editor_delete_confirm" or "editor_delete"), function()
    if value.work then status(value, "editor_busy"); return end
    if not value.deleteArmed then value.deleteArmed = true; status(value, "editor_delete_collection"); return end
    if collection.publication ~= "" then value.deleting = true; start(view, "unpublish", { operation = "unpublish", id = collection.publication })
    elseif drafts.removeCollection(collection) then value.collection = nil; value.deleteArmed = nil; status(value, "editor_collection_deleted")
    else status(value, "shovey_save_failed") end
  end)
  notice(view, value, height - 54)
end
function public.explore(view)
  local value = state(view)
  if not value then public.open(view, "explore"); return end
  header(view, "editor_explore")
  theme.text(text("editor_explore_note"), 16, 62, view.width - 32, 58, 14, "left")
  widget.draw(view, value.query, 16, 124, view.width - 144, 42, text("editor_search_hint"), value.focus == "query", function() value.focus = "query"; love.keyboard.setTextInput(true) end)
  button(view, view.width - 120, 124, 104, text("editor_search"), function() start(view, "find", { operation = "find", format = sharing.FORMAT, query = sharing.trim(value.query.text) }) end)
  view.scrollMax = math.max(0, #value.results * 64 - (view.height - 244))
  theme.scrollClip(view, 16, 180, view.width - 32, math.max(0, view.height - 244))
  for index, item in ipairs(value.results) do
    button(view, 16, 180 + (index - 1) * 64 - view.scroll, view.width - 32, item.title .. " · @" .. item.author.alias, function() fetch(view, item) end)
  end
  theme.unclip(view); notice(view, value, view.height - 58)
end
function public.import(view)
  local value = state(view)
  if not value then public.open(view, "import"); return end
  header(view, "editor_import")
  button(view, 16, 72, view.width - 32, text("editor_paste_collection"), function()
    if value.work or value.verify then status(value, "editor_busy"); return end
    local source = love.system.getClipboardText()
    if type(source) ~= "string" or #source > sharing.MAX then status(value, "editor_too_large"); return end
    local document = codec.read(source)
    beginVerify(view, document, "")
  end)
  notice(view, value, 130)
end
function public.key(view, key)
  local value = state(view)
  if not value or not value.focus or string.sub(view.page, 1, 7) ~= "editor_" then return false end
  local input = value.focus == "title" and value.title or value.query
  if (key == "return" or key == "kpenter") and (value.composition or value.committedAt == view.now) then return true end
  local result = widget.key(input, key)
  if result == "commit" then
    if value.focus == "title" then
      local collection = selected(value)
      local title = sharing.trim(input.text)
      if collection and collection.title ~= title then collection.title = title; if not drafts.saveCollection(collection) then status(value, "shovey_save_failed") end end
      blur(value)
    else start(view, "find", { operation = "find", format = sharing.FORMAT, query = sharing.trim(input.text) }) end
  elseif result == "blur" then blur(value) end
  return true
end
function public.textinput(view, textValue)
  local value = state(view)
  if not value or not value.focus or string.sub(view.page, 1, 7) ~= "editor_" then return false end
  if value.composition then value.committedAt = view.now end
  value.composition = nil
  field.insert(value.focus == "title" and value.title or value.query, textValue)
  return true
end
function public.textedited(view, textValue)
  local value = state(view)
  if not value or not value.focus or string.sub(view.page, 1, 7) ~= "editor_" then return false end
  value.composition = textValue ~= "" and textValue or nil
  return true
end
return public
