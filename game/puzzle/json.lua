-- Decoder for campaign files, atlas metadata, and editor documents.
local json = { null = {} }

local function escaped(code)
  if code < 0x80 then
    return string.char(code)
  elseif code < 0x800 then
    return string.char(0xc0 + math.floor(code / 64), 0x80 + code % 64)
  elseif code < 0x10000 then
    return string.char(0xe0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
  end
  return string.char(0xf0 + math.floor(code / 262144), 0x80 + math.floor(code / 4096) % 64,
    0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
end

local escapes = {
  ['"'] = '"', ["\\"] = "\\", ["/"] = "/",
  b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
}

local function parse(text, arrayField, rawField)
  local at = 1
  local size = #text
  local chunkSize = 8192
  local chunk, chunkStart, chunkEnd = "", 1, 0

  local function buffer()
    if at > chunkEnd then
      chunkStart = at
      chunkEnd = math.min(at + chunkSize - 1, size)
      chunk = string.sub(text, chunkStart, chunkEnd)
    end
    return at - chunkStart + 1
  end

  local function sequence(length)
    local offset = buffer()
    if at + length - 1 <= chunkEnd then
      return string.sub(chunk, offset, offset + length - 1)
    end
    return string.sub(text, at, at + length - 1)
  end

  local function peek()
    if at > chunkEnd then buffer() end
    local offset = at - chunkStart + 1
    return string.sub(chunk, offset, offset)
  end

  local function fail(message)
    error("JSON byte " .. tostring(at) .. ": " .. message)
  end

  local function skipSpace()
    while at <= size do
      if at > chunkEnd then buffer() end
      local offset = at - chunkStart + 1
      while offset <= #chunk do
        local byte = string.byte(chunk, offset)
        if byte ~= 32 and byte ~= 9 and byte ~= 10 and byte ~= 13 then
          at = chunkStart + offset - 1
          return
        end
        offset = offset + 1
      end
      at = chunkEnd + 1
    end
  end

  local function hex()
    local part = sequence(4)
    if #part ~= 4 or not string.match(part, "^%x+$") then
      fail("invalid Unicode escape")
    end
    at = at + 4
    return tonumber(part, 16)
  end

  local function readString()
    at = at + 1
    local parts
    while true do
      if at > size then
        fail("unterminated string")
      end
      do
        local offset = buffer()
        local stop = string.find(chunk, '["\\%z\001-\031]', offset)
        if not parts and stop and string.byte(chunk, stop) == 34 then
          at = chunkStart + stop
          return string.sub(chunk, offset, stop - 1)
        end
        parts = parts or {}
        if not stop then
          parts[#parts + 1] = string.sub(chunk, offset)
          at = chunkEnd + 1
          goto next_chunk
        end
        if stop > offset then
          parts[#parts + 1] = string.sub(chunk, offset, stop - 1)
        end
        local char = string.sub(chunk, stop, stop)
        at = chunkStart + stop
        if char == '"' then
          return table.concat(parts)
        end
        if char ~= "\\" then
          fail("control character in string")
        end
        char = peek()
        at = at + 1
        if char == "u" then
          local code = hex()
          if code >= 0xd800 and code <= 0xdbff then
            if sequence(2) ~= "\\u" then
              fail("missing low surrogate")
            end
            at = at + 2
            local low = hex()
            if low < 0xdc00 or low > 0xdfff then
              fail("invalid low surrogate")
            end
            code = 0x10000 + (code - 0xd800) * 1024 + low - 0xdc00
          elseif code >= 0xdc00 and code <= 0xdfff then
            fail("unexpected low surrogate")
          end
          parts[#parts + 1] = escaped(code)
        else
          if not escapes[char] then
            fail("invalid escape")
          end
          parts[#parts + 1] = escapes[char]
        end
      end
      ::next_chunk::
    end
  end

  local readValue, raw

  local function readContainer(object, depth)
    local result = {}
    local close = object and "}" or "]"
    at = at + 1
    skipSpace()
    if peek() == close then
      at = at + 1
      return result
    end
    while true do
      local key = #result + 1
      if object then
        if peek() ~= '"' then
          fail("expected property name")
        end
        key = readString()
        skipSpace()
        if peek() ~= ":" then
          fail("expected colon")
        end
        at = at + 1
      end
      if rawField and depth == 0 and object and key == rawField then
        skipSpace()
        local start = at
        result[key] = readValue(depth + 1)
        raw = string.sub(text, start, at - 1)
      else
        result[key] = readValue(depth + 1)
      end
      skipSpace()
      local nextChar = peek()
      at = at + 1
      if nextChar == close then
        return result
      end
      if nextChar ~= "," then
        fail("expected comma or " .. close)
      end
      skipSpace()
    end
  end

  readValue = function(depth)
    if depth > 64 then
      fail("document is too deeply nested")
    end
    skipSpace()
    local char = peek()
    if char == '"' then
      return readString()
    elseif char == "{" or char == "[" then
      return readContainer(char == "{", depth)
    elseif char == "t" and sequence(4) == "true" then
      at = at + 4
      return true
    elseif char == "f" and sequence(5) == "false" then
      at = at + 5
      return false
    elseif char == "n" and sequence(4) == "null" then
      at = at + 4
      return json.null
    end
    local start = at
    while char ~= "" and string.find("0123456789.eE+-", char, 1, true) do
      at = at + 1
      char = peek()
    end
    if at == start then
      fail("expected value")
    end
    local token
    if start >= chunkStart and at - 1 <= chunkEnd then
      token = string.sub(chunk, start - chunkStart + 1, at - chunkStart)
    else
      token = string.sub(text, start, at - 1)
    end
    local value = tonumber(token)
    -- Lua also accepts a leading plus and fractions without an integer part.
    if not value or not string.match(token, "^-?%d") or string.match(token, "^-?0%d") or
        string.match(token, "%.%D") or string.sub(token, -1) == "." then
      fail("invalid number")
    end
    return value
  end

  if arrayField then
    skipSpace()
    if peek() ~= "{" then fail("expected object") end
    at = at + 1
    local function property()
      skipSpace()
      if peek() ~= '"' then fail("expected property name") end
      local key = readString()
      skipSpace()
      if peek() ~= ":" then fail("expected colon") end
      at = at + 1
      skipSpace()
      return key
    end
    while property() ~= arrayField do
      readValue(1)
      skipSpace()
      if peek() ~= "," then fail("missing array field " .. arrayField) end
      at = at + 1
    end
    if peek() ~= "[" then fail("expected array") end
    at = at + 1
    local first, done = true, false
    return function()
      if done then return end
      skipSpace()
      if peek() == "]" then
        at = at + 1
        skipSpace()
        while peek() == "," do
          at = at + 1
          property()
          readValue(1)
          skipSpace()
        end
        if peek() ~= "}" then fail("expected end of object") end
        at = at + 1
        skipSpace()
        if at <= size then fail("trailing data") end
        done = true
        return
      end
      if not first then
        if peek() ~= "," then fail("expected another array item") end
        at = at + 1
      end
      first = false
      return readValue(2)
    end
  end

  local value = readValue(0)
  skipSpace()
  if at <= size then
    fail("trailing data")
  end
  return value, raw
end

function json.decode(text)
  local value = parse(text)
  return value
end

function json.arrayItems(text, field)
  return parse(text, field)
end

function json.fieldText(text, field)
  local _, raw = parse(text, nil, field)
  return raw
end

return json
