local wallet = require("./shop_state")
local chest = require("./daily_chest")
local track = require("./chest_track")
local account = require("../profile/account")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local shop = {}
local art = "assets/shovey/shop/"
local hintArt = "assets/shovey/controls/hint.png"

local function copy(key)
  return text("shovey_shop_" .. key)
end

local function preview(id)
  return "assets/shovey/sprites/" .. (id > 0 and "skin-" .. id .. "-" or "") .. "player-down.png"
end

local function amount(value, x, y, width, compact, dew, hint)
  local icon = compact and 18 or 26
  theme.art(hint and hintArt or art .. (dew and "dew.png" or "coins.png"), x, y + 2, icon, icon)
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
  view.shopTab = view.shopTab or "skins"
  view.shopOwner, view.shopDewAt = account.owner(), 0
  refresh(view)
end

function shop.back(view)
  if view.shopConfirm then
    view.shopConfirm, view.shopNotice, view.scroll = nil, nil, 0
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
  local paid = pack or wallet.paid[id]
  local price = hints and hints.price or wallet.prices[id]
  local name = hints and hintLabel(hints) or (pack and coinLabel(pack) or copy("skin_" .. wallet.names[id]))
  theme.art(hints and hintArt or (pack and art .. "coins.png" or preview(id)), x + (width - 104) / 2, y + 8, 104, 104)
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
        view.shopConfirm, view.shopNotice = nil, nil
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

local function hintCard(view, index, pack, x, y, w, h)
  local canBuy = view.coins >= pack.price
  local discount = math.floor(100 * (1 - pack.price / (pack.count * wallet.hintPacks[1].price)))
  local edge = index == 3 and 0xba8b39 or theme.border
  theme.box(x, y, w, h + 2, edge, nil, 16)
  theme.box(x + 1, y + 1, w - 2, h - 2, index == 3 and 0xffefc7 or theme.base, nil, 15)
  theme.text(hintLabel(pack), x + 5, y + 3, w - 10, 30, 19, "center", nil, true)
  local cx, size = x + w / 2, math.min(h - 96, w * 0.56)
  local top = y + 34
  if index > 1 then
    local offset = math.min(size * 0.35, (w - size) / 2 - 4)
    for side = -1, 1, 2 do
      theme.art(hintArt, cx - size * 0.34 + side * offset, top + size * 0.26, size * 0.68, size * 0.68)
    end
    theme.box(x + w - 54, y + 34, 49, 21, 0x865123, nil, 10)
    theme.text("-" .. discount .. "%", x + w - 54, y + 34, 49, 21, 14, "center", theme.selectedText)
  end
  theme.art(hintArt, cx - size / 2, top, size, size)
  local button = y + h - 52
  theme.box(x + 8, button, w - 16, 44, canBuy and theme.selected or 0xdcd5c3, nil, 13)
  theme.art(art .. "coins.png", cx - 31, button + 8, 28, 28)
  theme.text(tostring(pack.price), cx + 2, button, 38, 44, 20, "left", canBuy and theme.selectedText or theme.danger)
  if canBuy then
    theme.hit(view, x + 8, button, w - 16, 44, function()
      view.shopConfirm, view.scroll, view.shopNotice = index, 0, nil
    end, 13, "buy-hints-" .. pack.count)
  end
end

local function hints(view, x, y, width, cardHeight)
  local narrow = width < 460
  local w = narrow and (width - 10) / 2 or (width - 20) / 3
  theme.text(text("shovey_hint_bank") .. "  " .. wallet.hintBank(), x, y, width, 38, 18, "center", nil, true)
  y = y + 40
  for index, pack in ipairs(wallet.hintPacks) do
    local wide = narrow and index == 3
    if wide then y = y + cardHeight + 10 end
    hintCard(view, index, pack, wide and x or x + (index - 1) * (w + 10), y, wide and width or w, cardHeight)
  end
  theme.text(text("shovey_hint_loot"), x + 6, y + cardHeight + 8, width - 12, 30, 14, "center", nil, true)
end

local function skins(view, x, y, width, columns, count)
  local cardWidth = (width - (columns - 1) * 10) / columns
  for id = 0, count - 1 do
    local left = x + id % columns * (cardWidth + 10)
    local top = y + math.floor(id / columns) * 216
    local selected = id == view.skin
    local owned = wallet.owned(id)
    local price = wallet.prices[id] or 0
    local paid = wallet.paid[id]
    theme.box(left, top, cardWidth, 204, theme.base, selected and theme.selected or theme.border, 16)
    theme.art(preview(id), left + (cardWidth - 76) / 2, top + 8, 76, 76)
    theme.text(copy("skin_" .. wallet.names[id]), left + 4, top + 86, cardWidth - 8, 28, 17, "center", nil, true)
    if not owned and (price > 0 or paid) then
      amount(paid and wallet.dewText(paid.units) or price, left + 12, top + 120, cardWidth - 24, false, paid ~= nil)
    else
      theme.text(copy(id == 0 and "free" or (owned and "owned" or "locked")), left, top + 120, cardWidth, 28, 14)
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
          view.shopConfirm, view.scroll, view.shopNotice = id, 0, nil
        end
      end
    end
    theme.choice(view, left + 8, top + 156, cardWidth - 16, 40,
      copy(selected and "wearing" or (owned and "wear" or "buy")), action, selected)
  end
end

local function coinPacks(view, x, y, width, cardHeight)
  local narrow = width < 460
  local w = narrow and (width - 10) / 2 or (width - 20) / 3
  for index, pack in ipairs(wallet.packs) do
    local discount = math.floor(100 * (1 - pack.units * wallet.packs[1].coins / (pack.coins * wallet.packs[1].units)))
    local wide = narrow and index == 3
    if wide then y = y + cardHeight + 10 end
    local cardWidth = wide and width or w
    local left, top = wide and x or x + (index - 1) * (w + 10), y
    local edge = index == 3 and 0xba8b39 or theme.border
    theme.box(left, top, cardWidth, cardHeight + 2, edge, nil, 16)
    theme.box(left + 1, top + 1, cardWidth - 2, cardHeight - 2, index == 3 and 0xffefc7 or theme.base, nil, 15)
    theme.text(coinLabel(pack), left + 5, top + 3, cardWidth - 10, 30, 19, "center", nil, true)
    local cx, size = left + cardWidth / 2, math.min(cardHeight - 96, cardWidth * 0.56)
    local iconTop = top + 34
    if index > 1 then
      local offset = math.min(size * 0.35, (cardWidth - size) / 2 - 4)
      for side = -1, 1, 2 do
        theme.art(art .. "coins.png", cx - size * 0.34 + side * offset, iconTop + size * 0.26, size * 0.68, size * 0.68)
      end
      theme.box(left + cardWidth - 54, iconTop, 49, 21, 0x865123, nil, 10)
      theme.text("-" .. discount .. "%", left + cardWidth - 54, iconTop, 49, 21, 14, "center", theme.selectedText)
    end
    theme.art(art .. "coins.png", cx - size / 2, iconTop, size, size)
    local button = top + cardHeight - 52
    theme.box(left + 8, button, cardWidth - 16, 44, theme.selected, nil, 13)
    theme.art(art .. "dew.png", cx - 31, button + 8, 28, 28)
    theme.text(wallet.dewText(pack.units), cx + 2, button, 38, 44, 20, "left", theme.selectedText)
    theme.hit(view, left + 8, button, cardWidth - 16, 44, function()
      view.shopConfirm, view.scroll, view.shopNotice = index, 0, nil
    end, 13, "buy-coins-" .. pack.coins)
  end
end

local function dew(view, x, y, width)
  theme.text(copy("dew"), x, y + 4, width, 42, 22)
  amount(view.shopDew, x + (width - 112) / 2, y + 64, 112, false, true)
  theme.choice(view, x, y + 124, width, 44, copy("buy_dew"), function() view:open("profile", "dew") end)
end

function shop.draw(view)
  local dailyPage = view.page == "rewards"
  local owner = account.owner()
  if owner ~= view.shopOwner then shop.open(view) end
  wallet.pump(view.now)
  view.coins, view.skin, view.chest = wallet.balance(), wallet.skin(), chest.load()
  if not dailyPage and view.now >= view.shopDewAt then
    view.shopDew = wallet.dewText(wallet.dewBalance())
    view.shopDewAt = view.now + 1
  end
  local signedIn = owner ~= nil and owner ~= "" and not account.temporary()
  local profileX = view.width - (signedIn and 100 or 52)
  local font = theme.font(14)
  local second = dailyPage and tostring(wallet.hintBank()) or view.shopDew
  local balanceWidth = 24 + math.max(font:getWidth(tostring(view.coins)), font:getWidth(second))
  local caption = copy(dailyPage and "chest" or "shop")
  local left, right = 60 + balanceWidth, profileX - 6
  local inset = math.max(left, view.width - right)
  local stacked = right - left < theme.font(12):getWidth(caption)
  local headerHeight = stacked and 86 or 56
  theme.header(view, headerHeight, "", function() view:back() end)
  if stacked then
    theme.text(caption, 8, 50, view.width - 16, 34, 20, "center", nil, true)
  else
    if view.width - 2 * inset >= theme.font(20):getWidth(caption) then left, right = inset, view.width - inset end
    theme.text(caption, left, 0, right - left, 56, 20, "center", nil, true)
  end
  amount(view.coins, 56, 4, balanceWidth, true)
  amount(second, 56, 28, balanceWidth, true, not dailyPage, dailyPage)
  theme.icon(view, profileX, 4, 44, art .. "profile.png",
    function() view:open("profile") end, true)
  if signedIn then
    theme.icon(view, view.width - 52, 4, 44, art .. "trophy.png",
      function() view:open("profile", "leaderboard") end, true)
  end
  if dailyPage then
    track.draw(view, headerHeight, shop.claim)
    return
  end
  local width = math.min(view.width - 24, 900)
  local x, y = (view.width - width) / 2, headerHeight + 6
  local tabWidth = (width - 24) / 4
  for index, tab in ipairs({ "skins", "coins", "dew", "hints" }) do
    theme.choice(view, x + (index - 1) * (tabWidth + 8), y, tabWidth, 40,
      tab == "hints" and text("shovey_hint") or copy(tab), function()
        view.shopTab, view.shopConfirm, view.shopNotice, view.scroll = tab, nil, nil, 0
      end, view.shopTab == tab)
  end
  y = y + 50
  if view.shopNotice then
    theme.text(copy(view.shopNotice), x, y, width, 44, 14)
    y = y + 48
  end
  local inner = width - 16
  local columns = inner >= 740 and 4 or (inner >= 490 and 3 or 2)
  local skinCount = 8 + math.min(view.chest and view.chest.cycles or 0, #chest.skins)
  local cardHeight = width < 460 and 170 or math.min(248, math.max(176, view.height - y - 88))
  local content = math.ceil(skinCount / columns) * 216
  if view.shopConfirm then
    content = 320
  elseif view.shopTab == "hints" then
    content = 80 + (width < 460 and 2 * cardHeight + 10 or cardHeight)
  elseif view.shopTab == "coins" then
    content = width < 460 and 2 * cardHeight + 10 or cardHeight
  elseif view.shopTab == "dew" then
    content = 180
  end
  local height = view.height - y - 8
  if height <= 0 then
    return
  end
  view.scrollMax = math.max(0, content - height)
  view.scroll = math.min(view.scroll, view.scrollMax)
  theme.scrollClip(view, x, y, width, height)
  y = y - view.scroll
  if view.shopConfirm then
    confirm(view, x, y, width)
  elseif view.shopTab == "hints" then
    hints(view, x, y, width, cardHeight)
  elseif view.shopTab == "coins" then
    coinPacks(view, x, y, width, cardHeight)
  elseif view.shopTab == "dew" then
    dew(view, x, y, width)
  else
    skins(view, x, y, inner, columns, skinCount)
  end
  theme.unclip(view)
end

shop.refresh = refresh
return shop
