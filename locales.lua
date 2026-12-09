local i18n = require("./localize")
local locales = {}
local languageNames = {
  { "en", "English" }, { "cs", "Čeština" }, { "de", "Deutsch" }, { "es", "Español" },
  { "fr", "Français" }, { "id", "Bahasa Indonesia" }, { "it", "Italiano" }, { "ja", "日本語" },
  { "ko", "한국어" }, { "pt", "Português" }, { "ru", "Русский" }, { "zh", "中文" },
}
local current = 1
local catalogs, translations = {}, {}
local lookup

local function catalog(index)
  if catalogs[index] then
    return catalogs[index]
  end
  local code = languageNames[index][1]
  local text = assert(love.filesystem.read("src/locales/" .. code .. ".txt"))
  local rows = {}
  local start = 1
  while start <= #text do
    local stop = string.find(text, "\n---", start, true) or #text + 1
    local header = string.find(text, "\n", start, true)
    if header and header < stop and string.sub(text, start, start) == "[" then
      local key = string.sub(text, start + 1, header - 2)
      local value = string.sub(text, header + 1, stop - 1)
      rows[#rows + 1] = key .. "|" .. string.gsub(value, "\n", "\\n")
    end
    start = stop + 5
    while string.sub(text, start, start) == "\n" do
      start = start + 1
    end
  end
  catalogs[index] = i18n.localize(table.concat(rows, "\n"))
  return catalogs[index]
end

local function use(index)
  current = index
  lookup = catalog(index)
  translations = {}
end

function locales.load()
  local selected = love.filesystem.read("language")
  if type(selected) ~= "string" then
    local preferred = love.system.getPreferredLocales()
    selected = preferred and preferred[1]
  end
  local code = type(selected) == "string" and string.sub(selected, 1, 2) or "en"
  for index, language in ipairs(languageNames) do
    if language[1] == code then
      use(index)
      return
    end
  end
  use(1)
end

function locales.select(index)
  use(index)
  return love.filesystem.write("language", languageNames[index][1])
end

function locales.languages()
  return languageNames, current
end

function locales.text(key)
  if not translations[key] then
    local value = lookup(key)
    if value == key and current ~= 1 then
      value = catalog(1)(key)
    end
    translations[key] = string.gsub(value, "\\n", "\n")
  end
  return translations[key]
end

return locales
