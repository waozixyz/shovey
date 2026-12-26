local wallet = require("./shop_state")
local chest = require("./daily_chest")
local track = require("./chest_track")
local account = require("../profile/account")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local frame = require("./shop_frame")
local shop = {}
local art = "assets/shovey/shop/"
local hintArt = "assets/shovey/controls/hint.png"

local coinArt = { art .. "coins.png", art .. "coin-bag.png", art .. "coin-chest.png" }
local cream = 0xfff3ce

local function copy(key)
  return text("shovey_shop_" .. key)
end

local function preview(id)
  return "assets/shovey/sprites/" .. (id > 0 and "skin-" .. id .. "-" or "") .. "player-down.png"
end

local function amount(value, x, y, width, compact, dew)
  local icon = compact and 18 or 26
  theme.art(art .. (dew and "dew.png" or "coins.png"), x, y + 2, icon, icon)
  theme.text(tostring(value), x + icon + 4, y, width - icon - 4, icon + 4, compact and 14 or 16, "left")
end

local function refresh(view)
  wallet.load()
  wallet.pump(view.now)
  view.coins, view.skin = wallet.balance(), wallet.skin()
  view.chest = chest.load()
end

function shop.open(view)
  view.shopConfirm, view.shopNotice, view.chestFailedDay = nil, nil, nil
  view.shopJump, view.shopReturn = view.shopTab or "coins", nil
  view.shopOwner, view.shopDewAt = account.owner(), 0
  refresh(view)
end

function shop.back(view)
  if view.shopConfirm then
    view.shopConfirm, view.shopNotice, view.scroll = nil, nil, view.shopReturn or 0
    return true
  end
  return false
end

local function hintLabel(pack)
  return string.format(text(pack.count == 1 and "shovey_hint_single" or "shovey_hint_pack"), pack.count)
end

local function coinLabel(pack)
  return string.format(text("shovey_shop_coins_pack"), pack.coins)
end

local function confirm(view, x, y, width)
  local id, owner, tab = view.shopConfirm, view.shopOwner, view.shopTab
  local pack = view.shopTab == "coins" and wallet.packs[id]
  local hints = view.shopTab == "hints" and wallet.hintPacks[id]
  local paid = pack or (tab == "skins" and wallet.paid[id] or nil)
  local price = hints and hints.price or wallet.prices[id]
  local name = hints and hintLabel(hints) or (pack and coinLabel(pack) or copy("skin_" .. wallet.names[id]))
  theme.art(hints and hintArt or (pack and coinArt[id] or preview(id)), x + (width - 104) / 2, y + 8, 104, 104)
  theme.text(name, x, y + 116, width, 32, 22)
  amount(paid and wallet.dewText(paid.units) or price, x + (width - 88) / 2, y + 156, 88, false, paid ~= nil)
  local action
  if (paid and wallet.canPurchase()) or (not paid and price <= view.coins) then
    action = function()
      account.pump()
      if account.owner() ~= owner or view.shopOwner ~= owner or view.shopConfirm ~= id or view.shopTab ~= tab then return end
      local bought
      if hints then
        bought = wallet.buyHints(id)
      elseif pack then
        bought = wallet.buyCoins(id)
      else
        bought = wallet.buy(id)
      end
      view.shopDewAt = 0
      if bought then
        shop.back(view)
        if paid then
          view.shopNotice = "purchase_pending"
        elseif not hints then
          view.shopNotice = "wearing"
        end
      else
        view.shopNotice = "purchase_failed"
      end
      refresh(view)
    end
  end
  theme.choice(view, x, y + 202, width, 44, copy("confirm"), action, true)
  theme.choice(view, x, y + 256, width, 44, copy("cancel"), function() shop.back(view) end)
end

function shop.claim(view, shownDate, shownSlot)
  account.pump()
  local today = chest.today()
  if account.owner() ~= view.shopOwner or not chest.ready(view.chest, today) then return end
  if shownDate and shownDate ~= today then return end
  view.chestFailedDay = nil
  if not chest.claim(today, shownSlot) then view.chestFailedDay = today end
  refresh(view)
end

local function choose(view, tab, id)
  view.shopTab, view.shopConfirm, view.shopNotice = tab, id, nil
  view.shopReturn, view.scroll = view.scroll, 0
end

local function heading(label, x, y, w)
  local cx = x + w / 2
  for side = -1, 1, 2 do
    local tip = cx + side * w * 0.23
    theme.box(side < 0 and x or tip, y + 22, w * 0.27, 2, 0xc99a52)
    theme.color(0xffdc87)
    love.graphics.polygon("fill", tip - 6, y + 23, tip, y + 17, tip + 6, y + 23, tip, y + 29)
  end
  theme.text(label, x + w * 0.3, y, w * 0.4, 46, 23, "center", cream, true)
end

local function savings(cx, cy, percent)
  for layer = 1, 2 do
    theme.color(layer == 1 and 0x641329 or 0xcf2143)
    local radius = 28 - layer * 2
    for i = 0, 19 do
      local a, b = i * math.pi / 10, (i + 1) * math.pi / 10
      local r, s = radius - i % 2 * 5, radius - (i + 1) % 2 * 5
      love.graphics.polygon("fill", cx, cy, cx + math.cos(a) * r, cy + math.sin(a) * r * 0.84,
        cx + math.cos(b) * s, cy + math.sin(b) * s * 0.84)
    end
  end
  theme.text("-" .. percent .. "%", cx - 21, cy - 13, 42, 26, 15, "center", 0xffffff, true)
end

local function card(x, y, w, h, label, color)
  theme.box(x, y + 3, w, h, 0x160d18, nil, 9)
  theme.box(x, y, w, h, color, nil, 9)
  theme.box(x + 3, y + 3, w - 6, h - 45, 0xf6d6a0, nil, 6)
  theme.box(x + 6, y + 6, w - 12, h - 51, 0xffedc6, nil, 5)
  theme.text(label, x + 5, y + 3, w - 10, 28, 18, "center", 0x432317, true)
end

local function packs(view, tab, x, y, w, h)
  local coins = tab == "coins"
  local offers = coins and wallet.packs or wallet.hintPacks
  for index, pack in ipairs(offers) do
    local left = x + (index - 1) * (w + 6)
    local cx, button = left + w / 2, y + h - 42
    local enabled = coins or view.coins >= pack.price
    local color = coins and 0x287633 or (enabled and 0xa54c13 or 0x70564a)
    card(left, y, w, h, coins and coinLabel(pack) or hintLabel(pack), color)
    local size = math.min(w - 10, h - 77)
    local top = y + 30
    if not coins and index > 1 then
      for side = -1, 1, 2 do
        theme.art(hintArt, cx + size * (side * 0.26 - 0.23), top + size * 0.1, size * 0.46, size * 0.46)
      end
      size, top = size * 0.72, top + size * 0.23
    end
    theme.art(coins and coinArt[index] or hintArt, cx - size / 2, top, size, size)
    if index > 1 then
      local ratio = coins and pack.units * offers[1].coins / (pack.coins * offers[1].units)
        or pack.price / (pack.count * offers[1].price)
      savings(left + w - 25, button - 17, math.floor(100 * (1 - ratio)))
    end
    theme.art(coins and art .. "dew.png" or coinArt[1], cx - 33, button + 6, 30, 30)
    theme.text(coins and wallet.dewText(pack.units) or tostring(pack.price), cx, button, 38, 42, 20, "left", cream)
    if enabled then
      theme.hit(view, left, button, w, 42, function() choose(view, tab, index) end,
        6, "buy-" .. tab .. "-" .. (pack.coins or pack.count))
    end
  end
end

local function skins(view, x, y, w, h, count)
  for id = 0, count - 1 do
    local left = x + id % 3 * (w + 6)
    local top = y + math.floor(id / 3) * (h + 8)
    local selected = id == view.skin
    local owned = wallet.owned(id)
    local price = wallet.prices[id] or 0
    local paid = wallet.paid[id]
    card(left, top, w, h, copy("skin_" .. wallet.names[id]), selected and 0x287633 or 0x703887)
    local size = math.min(92, h - 102)
    theme.art(preview(id), left + (w - size) / 2, top + 31, size, size)
    if not owned and (price > 0 or paid) then
      amount(paid and wallet.dewText(paid.units) or price, left + w / 2 - 28, top + h - 69, 64, true, paid ~= nil)
    else
      theme.text(copy(id == 0 and "free" or (owned and "owned" or "locked")), left, top + h - 70, w, 26, 14)
    end
    local action
    if not selected and (owned or price > 0 or paid) then
      action = function()
        account.pump()
        if account.owner() ~= view.shopOwner then return end
        if owned then
          view.shopNotice = nil
          if not wallet.select(id) then
            view.shopNotice = "purchase_failed"
          end
          refresh(view)
        else
          choose(view, "skins", id)
        end
      end
    end
    local label = copy(selected and "wearing" or (owned and "wear" or "buy"))
    theme.text(label, left + 4, top + h - 42, w - 8, 42, 17, "center", cream, true)
    if action then theme.hit(view, left, top + h - 42, w, 42, action, 6, label) end
  end
end

function shop.draw(view)
  local dailyPage = view.page == "rewards"
  local owner = account.owner()
  if owner ~= view.shopOwner then shop.open(view) end
  wallet.pump(view.now)
  view.coins, view.skin, view.chest = wallet.balance(), wallet.skin(), chest.load()
  local signedIn = owner ~= nil and owner ~= "" and not account.temporary()
  if dailyPage then
    track.draw(view, signedIn, shop.claim)
    return
  end
  if view.now >= view.shopDewAt then
    view.shopDew = wallet.dewText(wallet.dewBalance())
    view.shopDewAt = view.now + 1
  end
  frame.backdrop(view, signedIn, view.shopDew)
  local width = math.min(view.width - 20, 612)
  local x = (view.width - width) / 2
  local header = math.min(88, view.height * 0.13)
  theme.clip(view, x, 54, width, header)
  frame.board(view, x, 54, width, header / 0.19, copy("shop"))
  theme.unclip(view)
  local y = 54 + header
  if view.shopNotice then
    theme.text(copy(view.shopNotice), x, y, width, 32, 15, "center", cream, true)
    y = y + 32
  end
  if view.shopConfirm then
    local w, height = math.min(360, width), view.height - y
    local left = (view.width - w) / 2
    view.scrollMax = math.max(0, 324 - height)
    view.scroll = math.min(view.scroll, view.scrollMax)
    theme.scrollClip(view, x, y, width, height)
    local top = y + math.max(0, (height - 324) / 2) - view.scroll
    theme.box(left, top + 4, w, 316, 0xffedc6, 0xb77d38, 14)
    confirm(view, left + 12, top + 6, w - 24)
    theme.unclip(view)
    return
  end
  local nav = view.height - 68
  local height = nav - y
  if height <= 0 then return end
  local count = 8 + math.min(view.chest and view.chest.cycles or 0, #chest.skins)
  local w = (width - 12) / 3
  local h = math.min(214, w + 62)
  local offsets = { coins = 0, hints = h + 56, skins = 2 * h + 144 }
  offsets.dew = offsets.skins + 48 + math.ceil(count / 3) * (h + 8)
  view.scrollMax = math.max(0, offsets.dew + 174 - height)
  if view.shopWidth ~= width then view.shopJump = view.shopJump or view.shopTab end
  view.shopWidth = width
  view.scroll = math.min(offsets[view.shopJump] or view.scroll, view.scrollMax)
  view.shopJump = nil
  theme.scrollClip(view, x, y, width, height)
  local top = y - view.scroll
  heading(copy("coins"), x, top, width)
  packs(view, "coins", x, top + 46, w, h)
  heading(text("shovey_hint_bank"), x, top + offsets.hints, width)
  packs(view, "hints", x, top + offsets.hints + 46, w, h)
  theme.text(text("shovey_hint_loot"), x + 4, top + offsets.skins - 40, width - 8, 38, 14, "center", cream, true)
  heading(copy("skins"), x, top + offsets.skins, width)
  skins(view, x, top + offsets.skins + 46, w, h, count)
  local dew = top + offsets.dew
  heading(copy("dew"), x, dew, width)
  theme.art(art .. "dew.png", view.width / 2 - 33, dew + 44, 66, 66)
  theme.choice(view, x, dew + 116, width, 44, copy("buy_dew"), function() view:open("profile", "dew") end, true)
  theme.unclip(view)

  local icons = { coins = coinArt[1], hints = hintArt, skins = preview(0), dew = art .. "dew.png" }
  local span = width / 4
  for _, tab in ipairs({ "coins", "hints", "skins", "dew" }) do
    if view.scroll >= math.min(offsets[tab], view.scrollMax) - 1 then view.shopTab = tab end
  end
  for index, tab in ipairs({ "coins", "hints", "skins", "dew" }) do
    local left = x + (index - 1) * span
    local selected = view.shopTab == tab
    local label = tab == "hints" and text("shovey_hint") or copy(tab)
    theme.box(left, nav, span, 68, selected and 0xffd678 or 0x4e2a23, 0x251421, 5)
    theme.art(icons[tab], left + span / 2 - 21, nav + 2, 42, 42)
    theme.text(label, left + 3, nav + 43, span - 6, 23, 15, "center", selected and 0x40221c or cream, true)
    theme.hit(view, left, nav, span, 68, function()
      view.shopJump, view.shopNotice = tab, nil
    end, 5, label)
  end
end

shop.refresh = refresh
return shop
