local json = require("../puzzle/json")
local codec = { decode = json.decode }
local arrays = { levels = true, members = true, cells = true, tiles = true, decorations = true, records = true, queue = true, collections = true, args = true, keys = true, events = true, locales = true }
function codec.quote(text)
  return '"' .. string.gsub(text, '[%c\\"]', function(char)
    return char == '\\' and '\\\\' or char == '"' and '\\"' or string.format("\\u%04x", string.byte(char))
  end) .. '"'
end
local function encode(value, key)
  local kind = type(value)
  if value == json.null or kind == "nil" then return "null"
  elseif kind == "string" then return codec.quote(value)
  elseif kind == "number" or kind == "boolean" then return tostring(value)
  elseif kind ~= "table" then error("invalid document value") end
  local parts = {}
  if #value > 0 or arrays[key] then
    for _, item in ipairs(value) do parts[#parts + 1] = encode(item) end
    return "[" .. table.concat(parts, ",") .. "]"
  end
  local keys = {}
  for name in pairs(value) do keys[#keys + 1] = name end
  table.sort(keys)
  for _, name in ipairs(keys) do parts[#parts + 1] = codec.quote(name) .. ":" .. encode(value[name], name) end
  return "{" .. table.concat(parts, ",") .. "}"
end
codec.encode = encode
function codec.read(text)
  if type(text) ~= "string" then return nil end
  local ok, value = pcall(json.decode, text)
  return ok and type(value) == "table" and value or nil
end
return codec
