local entity, ui
local openView = require("./open_view")
local theme = require("../ui/shovey_theme")
local shop = require("../shop/shop_state")
local locales = require("../i18n/locales")
local text = locales.text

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

function profile.open(view, section, invitation)
  openView(ui, entity, {
    app = "shovey",
    hostPumpsAccounts = true,
    section = section or "profile",
    invitation = invitation,
    edition = view.edition,
    achievements = {
      title = text("shovey_achievements"), label = "Shovey",
      read = function() return view.achievements.snapshot end,
    },
    language = locales.code(),
    touch = love.system.getOS() == "Android",
    background = hex(theme.base), surface = hex(0xfffcf3),
    text = hex(theme.textColor), border = hex(theme.border),
    accent = hex(theme.selected), accentText = hex(theme.selectedText),
  })
end

function profile.close()
  if ui.isOpen() then
    ui.close()
  end
end

local function back(view)
  if not ui.back() then view:back() end
end

function profile.draw(view)
  local x, y, width, height = love.window.getSafeArea()
  theme.box(0, 0, view.width, view.height, theme.base)
  theme.box(x + 8, y + 6, 44, 44, 0xd6d5bf, nil, 10)
  theme.color(theme.textColor)
  love.graphics.setLineWidth(1.5)
  love.graphics.line(x + 33, y + 22, x + 27, y + 28, x + 33, y + 34)
  love.graphics.setLineWidth(1)
  theme.hit(view, x + 8, y + 6, 44, 44, function() back(view) end, 10, text("shovey_shop_back"))
  theme.text(text("shovey_shop_profile"), x + 60, y + 6, width - 120, 44, 20, "center", nil, true)
  theme.box(x, y + 55, width, 1, theme.border)
  view.profileHand = ui.draw(x, y + 56, width, math.max(1, height - 56))
end

function profile.key(view, key)
  if key == "escape" then back(view) else ui.keypressed(key) end
end

return profile
