local i18n = require("./localize")
local getCatalog = require("./catalogs").catalog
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
  local rows = {}
  for _, isEditor in ipairs({ false, true }) do
    local text = getCatalog(code, isEditor)
    local key, lines = nil, {}
    local function commit()
      if key then
        while lines[#lines] == "" do table.remove(lines) end
        rows[#rows + 1] = key .. "|" .. table.concat(lines, "\\n")
      end
    end
    for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
      local nextKey = string.match(line, "^%[([%w_]+)%]$")
      if nextKey or line == "---" then
        commit()
        key, lines = nextKey, {}
      elseif key then
        lines[#lines + 1] = line
      end
    end
    commit()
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

function locales.code()
  return languageNames[current][1]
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
