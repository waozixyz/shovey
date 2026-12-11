local entity, ui
local theme = require("../ui/shovey_theme")
local shop = require("../shop/shop_state")
local locales = require("../i18n/locales")
local text = locales.text

-- Entity's profile in a Shovey window over the title, as in the original
-- player: the portrait shows the selected skin and opens the shared profile.

local profile = {}
function profile.install(provider, uiProvider)
  entity, ui = provider, uiProvider
end
local art = "assets/shovey/shop/"

local function hex(rgb)
  return string.format("#%06x", rgb)
end

function profile.portrait(view, x, y)
  local skin = shop.skin()
  theme.art(art .. (skin > 0 and "profile-skin-" .. skin .. "-96.png" or "profile-96.png"),
    x, y, 44, 44)
  theme.hit(view, x, y, 44, 44, function() view:open("profile") end, 22, "profile")
end

function profile.open(section, edition, invitation)
  local view = entity.profileView({
    app = "shovey",
    section = section or "profile",
    invitation = invitation,
    edition = edition,
    language = locales.code(),
    touch = love.system.getOS() == "Android",
    background = hex(theme.base), surface = hex(0xfffcf3),
    text = hex(theme.textColor), border = hex(theme.border),
    accent = hex(theme.selected), accentText = hex(theme.selectedText),
  })
  if not view then
    error("Entity cannot show its profile in " .. locales.code())
  end
  ui.open(view)
end

function profile.close()
  if ui.isOpen() then
    ui.close()
  end
end

-- The window stays inside the area the phone's keyboard and bars leave
-- visible, so the field being edited stays in view.
local function frame(view)
  local left, top, areaWidth, areaHeight = love.window.getSafeArea()
  local width, height = math.min(areaWidth - 32, 560), math.min(areaHeight - 32, 720)
  return left + math.floor((areaWidth - width) / 2), top + math.floor((areaHeight - height) / 2),
    width, height
end

-- A soft shadow lifts the window off the game, which stays as bright as it is.
local function shadow(x, y, width, height)
  for spread = 8, 1, -1 do
    theme.box(x - spread, y - spread + 4, width + spread * 2, height + spread * 2, 0x000000,
      nil, 14 + spread, 0.035)
  end
end

function profile.draw(view)
  view.targets = {}
  local x, y, width, height = frame(view)
  shadow(x, y, width, height)
  theme.box(x, y, width, height, theme.base, theme.border, 14)
  theme.text(text("shovey_shop_profile"), x + 48, y + 5, width - 96, 40, 22, "center", nil, true)
  theme.box(x + 1, y + 51, width - 2, 1, theme.border)
  local closeX, closeY = x + width - 42, y + 6
  theme.box(closeX, closeY, 36, 36, 0xd6d5bf, nil, 18)
  theme.color(theme.textColor)
  love.graphics.setLineWidth(1.5)
  love.graphics.line(closeX + 13, closeY + 13, closeX + 23, closeY + 23)
  love.graphics.line(closeX + 23, closeY + 13, closeX + 13, closeY + 23)
  love.graphics.setLineWidth(1)
  theme.hit(view, closeX - 4, closeY - 4, 44, 44, function() view:back() end, 22,
    text("shovey_shop_back"))
  ui.draw(x + 1, y + 52, width - 2, height - 66)
end

-- The window keeps the title visible without lending it the pointer,
-- keyboard or text input; Escape first closes Entity's own menus.
function profile.key(view, key)
  if key == "escape" then
    if not ui.back() then
      view:back()
    end
  else
    ui.keypressed(key)
  end
end

return profile
