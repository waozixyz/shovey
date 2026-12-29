local entity, ui
local openView = require("./open_view")
local theme = require("../ui/shovey_theme")
local locales = require("../i18n/locales")
local text = locales.text

local account = require("./account")
local achievements = require("./achievements")
local frame = require("../shop/shop_frame")
local profile = {}
function profile.install(provider, uiProvider)
  entity, ui = provider, uiProvider
end
local art = "assets/shovey/shop/"

local function hex(rgb)
  return string.format("#%06x", rgb)
end

function profile.portrait(view, x, y)
  -- Shop refresh owns leaderboard reporting. Draw the same skin as the board.
  local skin = view.skin or 0
  theme.art(art .. (skin > 0 and "profile-skin-" .. skin .. "-96.png" or "profile-96.png"),
    x, y, 44, 44)
  theme.hit(view, x, y, 44, 44, function() view:open("profile") end, 22, "profile")
end

function profile.open(view, section, invitation)
  view.dewModal = section == "buy-dew"
  local platform = love.system.getOS()
  openView(ui, entity, {
    app = "shovey",
    hostPumpsAccounts = true,
    section = section or "profile",
    invitation = invitation,
    edition = view.edition,
    achievements = {
      title = text("shovey_achievements"), label = "Shovey",
      read = function() return achievements.snapshot(view.achievements) end,
    },
    language = locales.code(),
    touch = platform == "Android",
    background = hex(0xffedc6), surface = hex(0xfff8e4),
    text = hex(0x432317), border = hex(0xb87b39),
    accent = hex(0x672d81), accentText = hex(0xfff8df),
  }, platform == "Web" and theme.fontPath() or nil)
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
  if view.dewModal then
    frame.garden(view)
    local guest = not account.owner() or account.owner() == "" or account.temporary()
    local w, h = math.min(480, width - 24), math.min(guest and 490 or 710, height - 36)
    x, y = x + math.floor((width - w) / 2), y + math.floor((height - h) / 2)
    theme.box(x - 6, y - 2, w + 12, h + 12, 0x160c20, nil, 10)
    theme.box(x - 5, y - 5, w + 10, h + 10, 0x20162e, 0xffc75f, 8)
    view.profileHand = ui.draw(x, y, w, h)
    frame.close(view, x + w - 26, y + 28, "close-dew")
    return
  end
  theme.box(0, 0, view.width, view.height, theme.base)
  view.profileHand = ui.draw(x, y, width, height)
  theme.box(x + 8, y + 6, 44, 44, 0x79378e, 0xffc75f, 12)
  theme.color(0xfff6dc)
  love.graphics.setLineWidth(3)
  love.graphics.line(x + 34, y + 19, x + 25, y + 28, x + 34, y + 37)
  love.graphics.setLineWidth(1)
  theme.hit(view, x + 8, y + 6, 44, 44, function() back(view) end, 10, text("shovey_shop_back"))
end

function profile.key(view, key)
  if key == "escape" then back(view) else ui.keypressed(key) end
end

return profile
