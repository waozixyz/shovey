local edit = require("./edit")
local rules = require("../puzzle/rules")
local drafts = { MAX_LEVELS = 400, MAX_ROUTE = 32768 }
local indexPath = "editor/classic-levels"

local function levelPath(id)
  return "editor/classic-" .. id
end

function drafts.name(text, limit)
  local stop = string.find(text, "[\r\n]")
  local length = math.min(stop and stop - 1 or #text, limit or 64)
  while length > 0 do
    local nextByte = string.byte(text, length + 1)
    if not nextByte or nextByte < 128 or nextByte >= 192 then break end
    length = length - 1
  end
  return string.sub(text, 1, length)
end

function drafts.readIndex(record)
  local catalog = { next = 1, levels = {} }
  if not record or record == "" then return catalog end
  if string.sub(record, 1, 3) ~= "I1\n" then return nil end
  for line in string.gmatch(string.sub(record, 4) .. "\n", "([^\n]+)\n") do
    local nextId = string.match(line, "^next (%d+)$")
    if nextId then
      if #nextId > 9 or tonumber(nextId) < 1 then return nil end
      catalog.next = tonumber(nextId)
    else
      local id, from, proof, completed, author, name = string.match(line, "^level (%d+) (%d+) ([spd%-]) ([01]) ([^ ]+) (.*)$")
      if not id or #id > 9 or #from > 9 or tonumber(id) < 1 or #catalog.levels >= drafts.MAX_LEVELS then return nil end
      catalog.levels[#catalog.levels + 1] = {
        id = tonumber(id), from = tonumber(from), proof = proof, completed = completed == "1",
        author = author ~= "-" and drafts.name(author, 32) or "", name = drafts.name(name),
      }
    end
  end
  if #catalog.levels > 0 and catalog.next <= catalog.levels[#catalog.levels].id then return nil end
  return catalog
end

function drafts.indexText(catalog)
  local lines = { "I1\nnext ", tostring(catalog.next), "\n" }
  for _, draft in ipairs(catalog.levels) do
    lines[#lines + 1] = string.format("level %d %d %s %s %s %s\n", draft.id, draft.from, draft.proof,
      draft.completed and "1" or "0", draft.author ~= "" and draft.author or "-", draft.name)
  end
  return table.concat(lines)
end

function drafts.readLevel(record)
  if not record or string.sub(record, 1, 3) ~= "E1\n" then return nil end
  local board, route = nil, ""
  for line in string.gmatch(string.sub(record, 4) .. "\n", "([^\n]+)\n") do
    if string.sub(line, 1, 6) == "board " then
      board = edit.read(string.sub(line, 7))
      if not board then return nil end
    elseif string.sub(line, 1, 6) == "route " then
      route = string.sub(line, 7)
    else
      return nil
    end
  end
  if board and edit.player(board) >= 0 and #route <= drafts.MAX_ROUTE then
    return board, route
  end
end

function drafts.load()
  return drafts.readIndex(love.filesystem.read(indexPath))
end

function drafts.saveIndex(catalog)
  local record = drafts.indexText(catalog)
  return #record < 65000 and love.filesystem.createDirectory("editor") and love.filesystem.write(indexPath, record)
end

function drafts.loadLevel(draft)
  return drafts.readLevel(love.filesystem.read(levelPath(draft.id)))
end

function drafts.saveLevel(draft, board, route)
  return love.filesystem.createDirectory("editor") and
    love.filesystem.write(levelPath(draft.id), "E1\nboard " .. edit.hex(board) .. "\nroute " .. route .. "\n")
end

function drafts.add(catalog, from, board)
  if #catalog.levels >= drafts.MAX_LEVELS then return nil end
  local draft = { id = catalog.next, from = from, proof = "-", completed = false, author = "", name = "" }
  if not drafts.saveLevel(draft, board, "") then return nil end
  catalog.levels[#catalog.levels + 1], catalog.next = draft, catalog.next + 1
  if drafts.saveIndex(catalog) then return draft end
  catalog.next = draft.id
  table.remove(catalog.levels)
  love.filesystem.remove(levelPath(draft.id))
end

function drafts.remove(catalog, draft)
  for index, entry in ipairs(catalog.levels) do
    if entry == draft then
      table.remove(catalog.levels, index)
      if drafts.saveIndex(catalog) then
        love.filesystem.remove(levelPath(draft.id))
        return true
      end
      table.insert(catalog.levels, index, draft)
      return false
    end
  end
end

local function quote(value)
  return '"' .. string.gsub(value, '[%c\\"]', function(char)
    return char == '\\' and '\\\\' or char == '"' and '\\"' or string.format("\\u%04x", string.byte(char))
  end) .. '"'
end

function drafts.export(catalog, name)
  local entries = {}
  for _, draft in ipairs(catalog.levels) do
    if draft.proof ~= "-" then
      local board, route = drafts.loadLevel(draft)
      if board and route ~= "" then
        local fields = { '"edition":"classic"', '"name":' .. quote(name(draft)), '"route":' .. quote(route) }
        if draft.from > 0 then fields[#fields + 1] = '"number":' .. draft.from end
        local hex = edit.hex(board)
        local layers = { "cells", "tiles", "decorations" }
        local stride = rules.SHOVEY_WIDTH * 2
        for layer = 1, #hex / (rules.SHOVEY_CELLS * 2) do
          local rows = {}
          for row = 0, rules.SHOVEY_HEIGHT - 1 do
            local start = ((layer - 1) * rules.SHOVEY_HEIGHT + row) * stride + 1
            rows[#rows + 1] = quote(string.sub(hex, start, start + stride - 1))
          end
          fields[#fields + 1] = quote(layers[layer]) .. ":[" .. table.concat(rows, ",") .. "]"
        end
        entries[#entries + 1] = "{" .. table.concat(fields, ",") .. "}"
      end
    end
  end
  return '{"format":"shovey-edits-1","levels":[' .. table.concat(entries, ",\n") .. ']}\n', #entries
end

return drafts
