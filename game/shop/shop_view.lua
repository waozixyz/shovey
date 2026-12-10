local wallet = require("./shop_state")
local chest = require("./daily_chest")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local shop = {}
local art = "assets/shovey/shop/"

local function copy(key)
  return text("shovey_shop_" .. key)
end

local function preview(id)
  return "assets/shovey/sprites/" .. (id > 0 and "skin-" .. id .. "-" or "") .. "player-down.png"
end

local function amount(value, x, y, width, compact)
  local icon = compact and 18 or 26
  theme.art(art .. "coins.png", x, y + 2, icon, icon)
  theme.text(tostring(value), x + icon + 4, y, width - icon - 4, icon + 4, compact and 14 or 16, "left")
end

local function refresh(view)
  wallet.load()
  view.coins, view.skin = wallet.balance(), wallet.skin()
  view.chest = chest.load()
end

function shop.open(view)
  view.shopConfirm, view.shopNotice = nil, nil
  view.shopTab = view.shopTab or "skins"
  refresh(view)
end

function shop.back(view)
  if view.shopConfirm then
    view.shopConfirm, view.shopNotice, view.scroll = nil, nil, 0
    return true
  end
  return false
end

local function confirm(view, x, y, width)
  local id = view.shopConfirm
  local price = id == "hints" and 30 or wallet.prices[id]
  local name = id == "hints" and text("shovey_hint_pack") or copy("skin_" .. wallet.names[id])
  if id == "hints" then
    theme.text(name, x, y + 16, width, 100, 20)
  else
    theme.art(preview(id), x + (width - 104) / 2, y + 8, 104, 104)
    theme.text(name, x, y + 116, width, 32, 22)
  end
  amount(price, x + (width - 88) / 2, y + (id == "hints" and 120 or 156), 88)
  local action
  if price <= view.coins then
    action = function()
      local bought
      if id == "hints" then
        bought = wallet.buyHints()
      else
        bought = wallet.buy(id)
      end
      refresh(view)
      if bought then
        view.shopConfirm, view.shopNotice = nil, nil
        if id ~= "hints" then
          view.shopNotice = "wearing"
        end
      else
        view.shopNotice = "purchase_failed"
      end
    end
  end
  theme.choice(view, x, y + 202, width, 44, copy("confirm"), action, true)
  theme.choice(view, x, y + 256, width, 44, copy("cancel"), function() shop.back(view) end)
end

local function daily(view, x, y, width)
  local today = chest.today()
  local ready = chest.ready(view.chest, today)
  local left = x + (width - 130) / 2
  if ready then theme.rewardGlow(left, y, 130, 112, view.now) end
  theme.art(art .. (ready and "chest-open.png" or "chest-closed.png"), left, y, 130, 112)
  if ready then theme.goldSparkles(left, y, 130, 112, view.now) end
  local action
  if ready then
    amount(chest.prizes[chest.day(view.chest, today)], x + (width - 88) / 2, y + 128, 88)
    action = function()
      view.shopNotice = chest.claim(chest.today()) and "claimed" or "purchase_failed"
      refresh(view)
    end
  end
  theme.choice(view, x, y + 180, width, 44, copy(ready and "claim" or "chest_wait"), action, ready)
end

local function hints(view, x, y, width)
  theme.text(text("shovey_hint_pack"), x, y, width, 44, 20)
  theme.text(tostring(wallet.hintBank()), x, y + 50, width, 44, 20)
  theme.text(text("shovey_hint_loot"), x, y + 100, width, 80, 16)
  amount(30, x + (width - 88) / 2, y + 186, 88)
  theme.choice(view, x, y + 230, width, 44, copy("buy"), view.coins >= 30 and function()
    view.shopConfirm, view.scroll, view.shopNotice = "hints", 0, nil
  end or nil)
end

local function skins(view, x, y, width, columns)
  local cardWidth = (width - (columns - 1) * 10) / columns
  for id = 0, 7 do
    local left = x + id % columns * (cardWidth + 10)
    local top = y + math.floor(id / columns) * 216
    local selected = id == view.skin
    local owned = wallet.owned(id)
    local price = wallet.prices[id]
    theme.box(left, top, cardWidth, 204, theme.base, selected and theme.selected or theme.border, 16)
    theme.art(preview(id), left + (cardWidth - 76) / 2, top + 8, 76, 76)
    theme.text(copy("skin_" .. wallet.names[id]), left + 4, top + 86, cardWidth - 8, 28, 17)
    if not owned and price > 0 then
      amount(price, left + 12, top + 120, cardWidth - 24)
    else
      theme.text(copy(id == 0 and "free" or (owned and "owned" or "locked")), left, top + 120, cardWidth, 28, 14)
    end
    local action
    if not selected and (owned or price > 0) then
      action = function()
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
      copy(selected and "wearing" or (owned and "wear" or (price > 0 and "buy" or "locked"))), action, selected)
  end
end

function shop.draw(view)
  local dailyPage = view.page == "rewards"
  theme.header(view, 56, copy(dailyPage and "chest" or "shop"), function() view:back() end)
  amount(view.coins, 56, 4, 60, true)
  local width = math.min(view.width - 24, 900)
  local x, y = (view.width - width) / 2, 62
  if not dailyPage then
    local tabWidth = (width - 8) / 2
    for index, tab in ipairs({ "skins", "hints" }) do
      theme.choice(view, x + (index - 1) * (tabWidth + 8), y, tabWidth, 40,
        tab == "skins" and copy(tab) or text("shovey_hint"), function()
          view.shopTab, view.shopConfirm, view.shopNotice, view.scroll = tab, nil, nil, 0
        end, view.shopTab == tab)
    end
    y = y + 50
  end
  if view.shopNotice then
    theme.text(copy(view.shopNotice), x, y, width, 44, 14)
    y = y + 48
  end
  local inner = width - 16
  local columns = inner >= 740 and 4 or (inner >= 490 and 3 or 2)
  local content = math.ceil(8 / columns) * 216
  if view.shopConfirm then
    content = 320
  elseif dailyPage then
    content = 232
  elseif view.shopTab == "hints" then
    content = 280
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
  elseif dailyPage then
    daily(view, x, y, width)
  elseif view.shopTab == "hints" then
    hints(view, x, y, width)
  else
    skins(view, x, y, inner, columns)
  end
  theme.unclip(view)
end

shop.refresh = refresh
return shop
