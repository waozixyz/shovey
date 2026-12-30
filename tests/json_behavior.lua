-- The reader every document goes through agrees with the one that reads
-- campaign files part by part, on good documents and on broken ones.
local json = require("../game/puzzle/json")

local function same(left, right)
  if type(left) ~= "table" or type(right) ~= "table" or left == json.null or right == json.null then return left == right end
  for key, value in pairs(left) do if not same(value, right[key]) then return false end end
  for key in pairs(right) do if left[key] == nil then return false end end
  return true
end

local good = { "0", "-0", "7", "-12.5", "1e3", "-0.5e+2", "1.25E-2", "9007199254740991", "123456789012345678901", "0.1", "true", "false",
  "null", '""', '"plain"', '"a\\"b\\\\c\\/d\\b\\f\\n\\r\\t"', '"\\u0041\\u00e9\\u20ac\\ud83d\\ude00\\u0000"', '"\195\169 \226\130\172"',
  "[]", "{}", "[ ]", "{ }", "[1,2,3]", "[null,1,null]", '{"a":null,"b":[{}],"c":{"d":[1,[2,[3]]]}}', '{"a":1,"a":2}',
  ' \t\r\n{ "a" : [ 1 , "two" , false ] } \n', '{"":1}', '"' .. string.rep("long text ", 2000) .. '"',
  string.rep("[", 60) .. string.rep("]", 60),
  '{"status":"done","document":{"game":"shovey","unlocked":12,"completed":"110111","updated_at":1798586485000}}' }
for index, text in ipairs(good) do
  local value = json.decode(text)
  assert(same(value, json.arrayItems('{"items":[' .. text .. ']}', "items")()), "document " .. index)
end
assert(json.decode("null") == json.null and json.decode("[null]")[1] == json.null)
assert(json.decode('"\\u00e9"') == "\195\169" and #json.decode('"\\u0000"') == 1)

local bad = { "", " ", "01", "-", "1.", "1e", "1e+", "0x10", "nan", "tru", "nulls", "[", "[1", "[1,", "[1,]", "[,1]", "{", '{"a"',
  '{"a":', '{"a":1', '{"a":1,}', "{a:1}", '{"a" 1}', '"open', '"bad \\x"', '"\\u12"', '"\\ud800"', '"\\ud800\\u0041"', '"\\udc00"',
  '"line\nbreak"', '"zero\0"', "1 2", "{} x", "[1}", '{"a":1]', string.rep("[", 70) .. string.rep("]", 70) }
for index, text in ipairs(bad) do
  local parts = pcall(json.fieldText, text, "a")
  assert(not parts and not pcall(json.decode, text), "broken document " .. index)
end
for _, token in ipairs({ "+1", ".5", "-.5" }) do
  assert(not pcall(json.decode, token))
  assert(not pcall(json.fieldText, '{"a":' .. token .. '}', "a"))
  assert(not pcall(json.arrayItems('{"items":[' .. token .. ']}', "items")))
end
assert(not pcall(json.decode, "+1") and not pcall(json.decode, ".5"))
assert(not pcall(json.decode, nil) and not pcall(json.decode, {}))
print("Both readers agree on " .. #good .. " good and " .. #bad .. " broken documents")
