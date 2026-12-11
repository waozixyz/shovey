local codec = require("./codec")
local edit = require("./edit")
local field = require("./field")
local rules = require("../puzzle/rules")
local replay = require("../puzzle/level_replay")
local sharing = { FORMAT = "shovey-levels-1", MAX = 245760, LEVELS = 200, RESULTS = 50 }
function sharing.trim(value) return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", "")) end
function sharing.level(name, board, route)
  local result = { name = name, route = route }
  local hex, stride = edit.hex(board), rules.SHOVEY_WIDTH * 2
  for index, layer in ipairs({ "cells", "tiles", "decorations" }) do
    if #hex >= index * rules.SHOVEY_CELLS * 2 then
      result[layer] = {}
      for row = 0, rules.SHOVEY_HEIGHT - 1 do
        local at = ((index - 1) * rules.SHOVEY_HEIGHT + row) * stride + 1
        result[layer][#result[layer] + 1] = string.sub(hex, at, at + stride - 1)
      end
    end
  end
  return result
end
function sharing.board(value)
  if type(value) ~= "table" or type(value.name) ~= "string" or #value.name > 64 or not field.valid(value.name) or
    type(value.route) ~= "string" or #value.route < 1 or #value.route > 32768 or string.find(value.route, "[^0-3ft]") then return nil end
  local parts = {}
  for index, key in ipairs({ "cells", "tiles", "decorations" }) do
    local rows = value[key]
    if rows ~= nil then
      if type(rows) ~= "table" or #rows ~= rules.SHOVEY_HEIGHT then return nil end
      if index == 3 and value.tiles == nil then return nil end
      for _, row in ipairs(rows) do
        if type(row) ~= "string" or #row ~= rules.SHOVEY_WIDTH * 2 or string.find(row, "[^%x]") then return nil end
        parts[#parts + 1] = row
      end
    elseif index == 1 then return nil end
  end
  local source = edit.read(table.concat(parts))
  return source and edit.player(source) >= 0 and source or nil
end
function sharing.document(title, levels)
  title = sharing.trim(title)
  if title == "" or #title > 80 or not field.valid(title) or #levels < 1 or #levels > sharing.LEVELS then return nil end
  local document = { format = sharing.FORMAT, edition = "classic", title = title, levels = levels }
  return #codec.encode(document) <= sharing.MAX and document or nil
end
function sharing.read(document)
  if type(document) ~= "table" or document.format ~= sharing.FORMAT or document.edition ~= "classic" or
    type(document.title) ~= "string" or sharing.trim(document.title) == "" or #document.title > 80 or not field.valid(document.title) or
    type(document.levels) ~= "table" or #document.levels < 1 or #document.levels > sharing.LEVELS then return nil end
  return #codec.encode(document) <= sharing.MAX and document or nil
end
function sharing.verify(document, owner, author)
  document = sharing.read(document)
  return document and { document = document, owner = owner, author = author or "", at = 1, added = 0, refused = 0 } or nil
end
-- Route verification is bounded per frame and retains the account identity.
function sharing.step(work, save, currentOwner)
  if currentOwner() ~= work.owner then work.error = "editor_signed_out"; return true end
  if work.at > #work.document.levels then return true end
  local value = work.document.levels[work.at]
  if not work.game then
    work.board = sharing.board(value)
    work.game, work.cursor = {}, 1
    if not work.board or not rules.ShoveyLoadData(work.game, 0, edit.hex(work.board)) then
      work.game, work.board = nil, nil
      work.refused, work.at = work.refused + 1, work.at + 1
      return false
    end
  end
  local stop = math.min(#value.route, work.cursor + 299)
  for at = work.cursor, stop do replay.action(work.game, string.sub(value.route, at, at)) end
  work.cursor = stop + 1
  if work.cursor > #value.route then
    if work.game.won and not work.game.lost then
      if currentOwner() ~= work.owner then work.error = "editor_signed_out"; return true end
      local saved = save(value, work.board, work.author)
      if not saved then work.error = "shovey_save_failed"; return true end
      if saved == "refused" then work.refused = work.refused + 1 else work.added = work.added + 1 end
    else work.refused = work.refused + 1 end
    work.game, work.board, work.at = nil, nil, work.at + 1
  end
  return work.at > #work.document.levels
end
function sharing.start(request, owner)
  local encoded = codec.encode(request)
  if #encoded > 262144 then return nil, "editor_too_large" end
  return { request = encoded, owner = owner, next = 0 }
end
local errors = { offline = "editor_offline", busy = "editor_busy", ["signed-out"] = "editor_signed_out", ["too-large"] = "editor_too_large", unavailable = "editor_share_unavailable", forbidden = "editor_share_rejected", invalid = "editor_share_invalid", ["not-found"] = "editor_share_failed" }
function sharing.poll(work, now, service, currentOwner)
  if work.done then return true end
  local function stale() return currentOwner() ~= work.owner end
  if stale() then work.error, work.done = "editor_signed_out", true; return true end
  if now < work.next then return false end
  local request = work.id and codec.encode({ operation = "status", request = work.id }) or work.request
  local response = service(request)
  if stale() then work.error, work.done = "editor_signed_out", true; return true end
  if type(response) ~= "string" then work.error, work.done = "editor_share_unavailable", true; return true end
  if #response > 524288 then work.error, work.done = "editor_too_large", true; return true end
  local result = codec.read(response)
  if stale() then work.error, work.done = "editor_signed_out", true; return true end
  if result and result.status == "pending" and (work.id or (type(result.request) == "number" and result.request > 0 and result.request == math.floor(result.request))) then
    work.id, work.next = work.id or result.request, now + 1
    return false
  end
  work.done = true
  if result and result.status == "done" then work.answer = result
  else work.reason = result and (result.error or result.status); work.error = errors[work.reason] or "editor_share_failed" end
  return true
end
return sharing
