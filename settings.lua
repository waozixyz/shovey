local theme = require("./shovey_theme")
local locales = require("./locales")
local text = locales.text
local settings = {}
local art = "assets/shovey/controls/"

function settings.load(view)
  view.muted = love.filesystem.read("sound") == "muted"
  view.pad = love.filesystem.read("controls") == "on"
end

local function option(view, x, y, width, caption, selected, action)
  theme.box(x, y, width, 44, selected and theme.selected or 0xffedc5, nil, 12)
  theme.text(caption, x + 8, y, width - 16, 44, 16, "center", selected and theme.selectedText or nil, true)
  theme.hit(view, x, y, width, 44, action)
end

function settings.draw(view)
  local width = view.width - 48
  theme.header(view, 56, text("shovey_settings"), function() view:back() end)
  theme.text(text("shovey_sound"), 16, 72, width / 2, 44, 18, "left")
  theme.icon(view, width - 32, 72, 44, art .. (view.muted and "sound-off.png" or "sound-on.png"), function()
    local muted = not view.muted
    if love.filesystem.write("sound", muted and "muted" or "on") then
      view.muted = muted
      if muted and view.sound then
        view.sound:stop()
      end
    end
  end, true)
  theme.text(text("shovey_controls_setting"), 16, 132, width, 28, 16, "left")
  local half = (width - 8) / 2
  option(view, 16, 166, half, text("shovey_controls_swipe"), not view.pad, function()
    if love.filesystem.write("controls", "off") then
      view.pad = false
    end
  end)
  option(view, 24 + half, 166, half, text("shovey_controls_pad"), view.pad, function()
    if love.filesystem.write("controls", "on") then
      view.pad = true
    end
  end)
  local names, current = locales.languages()
  local offset = view.scroll
  local y = 226
  theme.clip(view, 16, y, width, math.max(1, view.height - y - 12))
  view.scrollMax = math.max(0, 6 * 52 - (view.height - y - 12))
  for index, language in ipairs(names) do
    option(view, 16 + (index - 1) % 2 * (half + 8), y + math.floor((index - 1) / 2) * 52 - offset,
      half, language[2], index == current, function() locales.select(index) end)
  end
  theme.unclip(view)
end

return settings
