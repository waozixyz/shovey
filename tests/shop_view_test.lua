local store = require("./shop_storage_fixture").new()
local account = require("../game/profile/account")
local board = require("../game/play/shovey_board")
local chest = require("../game/shop/daily_chest")
local fixture = require("./test_support")
local json = require("../game/puzzle/json")
local locales = require("../game/i18n/locales")
local rules = require("../game/puzzle/rules")
local shop = require("../game/shop/shop_view")
local theme = require("../game/ui/shovey_theme")
local title = require("../game/ui/title")
local wallet = require("../game/shop/shop_state")
local labels, pictures = {}, {}
local function noop() end
local frames, rims, viewWidth = 0, 0
love.graphics = { rectangle = noop, ellipse = noop, circle = noop, line = noop, polygon = noop,
  setScissor = noop, setColor = noop, setFont = noop, setLineWidth = noop,
  setBlendMode = noop, clear = noop, newQuad = noop,
  getCanvas = noop, getDPIScale = function() return 1 end,
  newCanvas = function(width, height)
    if width == 44 and height == 44 then
      return { name = "rim", renderTo = function(_, render)
        rims = rims + 1
        render()
      end }
    end
    if height ~= 69 then
      -- Whoever draws this picture shows what was painted into it.
      return { name = "garden", getDPIScale = function() return 1 end, release = noop,
        renderTo = function(image, render)
          local outerLabels, outerPictures = labels, pictures
          labels, pictures = {}, {}
          render()
          image.labels, image.pictures = labels, pictures
          labels, pictures = outerLabels, outerPictures
        end }
    end
    assert(width == math.min(viewWidth - 40, 348) and height == 69)
    return { name = "actions", renderTo = function(_, render)
      frames = frames + 1
      render()
    end }
  end,
  newImage = function(path)
    assert(#fixture.read(path) > 0)
    return { name = path, setFilter = noop, getWidth = function() return 32 end, getHeight = function() return 32 end }
  end,
  newFont = function(size)
    return { getWidth = function(_, value) return #value * size / 2 end, getHeight = function() return size end }
  end,
  draw = function(image)
    pictures[image.name] = true
    for name in pairs(image.pictures or {}) do pictures[name] = true end
    for label in pairs(image.labels or {}) do labels[label] = true end
  end,
  printf = function(value) labels[value] = true end,
}
locales.load()
local text = locales.text
local function copy(key) return text("shovey_shop_" .. key) end

store.owner = store.a
local requests, units = {}, 12000000
account.pump = noop
account.shop = function(request)
  if request ~= "status" then requests[#requests + 1] = request end
  return string.format('{"status":"%s","owner":"%s","connected":true,"shovey_owned":0,"shovey_coins":500}',
    request == "status" and "done" or "pending", store.owner)
end
local reports = 0
account.leaderboard = function()
  reports = reports + 1
  return '{"status":"unavailable"}'
end
account.dew = function(request)
  assert(request == "balance")
  return string.format('{"units":%d}', units)
end
local day, second = 20000, 86399
os.time = function() return day * 86400 + second end

local view = require("../game/player")
view.width, view.height, view.coins = 320, 568, 0
function view:latestLevel() return 1 end
love.system = { getOS = function() return "Linux" end }
love.window = { getSafeArea = function() return 0, 0, view.width, view.height end }
local overlay
view:installEntity({ profileView = function(request)
  assert(request.app == "shovey" and request.edition == "direct" and request.language == "en" and not request.touch)
  return request
end }, {
  open = function(createView)
    assert(not overlay)
    overlay = createView()
    assert(createView() == overlay)
  end,
  draw = function(x, y, w, h) assert(x > 0 and y > 0 and w < view.width and h < view.height) end,
  isOpen = function() return overlay ~= nil end,
  close = function() overlay = nil end,
  back = function() return false end,
})
local function draw(width, height)
  view.width, view.height = width or view.width, height or view.height
  view.now = view.now + 1
  view.targets, labels, pictures = {}, {}, {}
  if view.page == "title" then
    view.chest = chest.load()
    viewWidth = view.width
    title.draw(view)
  elseif view.page == "profile" and view.dewModal then
    require("../game/profile/entity_profile").draw(view)
  elseif view.page == "shop" or view.page == "rewards" then
    shop.draw(view)
  end
  for _, target in ipairs(view.targets) do
    assert(target.left >= 0 and target.right <= view.width and target.top >= 0 and target.bottom <= view.height)
  end
end
local function find(id, number)
  for _, target in ipairs(view.targets) do
    if target.id == id then
      number = (number or 1) - 1
      if number == 0 then return target end
    end
  end
end
local function activate(id, number)
  local target = assert(find(id, number), id)
  local x, y = (target.left + target.right) / 2, (target.top + target.bottom) / 2
  assert(theme.targetAt(view, x, y) == target, id)
  target.action(x, y)
  draw()
end

local stall = "assets/shovey/shop/stall.png"
local missions = "missions"
local back = "assets/shovey/controls/back.png"
local profile = "assets/shovey/shop/profile.png"
local trophy = "assets/shovey/shop/trophy.png"
for _, size in ipairs({ { 320, 568 }, { 900, 500 } }) do
  local before = frames
  draw(size[1], size[2])
  draw()
  assert(frames == before + 1 and pictures.actions and find("levels"))
  assert(rims == 1 and pictures.rim, "reuse the icon rim across redraws and resizes")
  local market, daily = assert(find(stall)), assert(find(missions))
  assert(find("profile").x == 12 and market.x == size[1] - 56)
  assert(daily.x == market.x and daily.y >= market.y + market.height and labels["0"])
  assert(pictures[stall] and pictures["assets/shovey/shop/book.png"] and pictures["assets/shovey/shop/check-in.png"])
  assert(pictures["assets/shovey/shop/dew.png"] and labels["12"])
  assert(not find("next-cover") and not find("previous-cover") and not find("Open"))
end
draw(320, 568)
activate(trophy)
assert(view.page == "achievements")
view:back(); draw()
activate("balance-dew")
assert(view.page == "profile" and overlay.section == "buy-dew")
view:back(); draw()
assert(view.page == "title")
view.shopTab = "skins"
activate("balance-coins")
assert(view.page == "shop" and view.shopTab == "coins" and find("buy-coins-900"))
activate(back)
activate(stall)
assert(view.page == "shop" and view.shopDew == "12" and view.coins == 500 and #requests == 0)
assert(view.shopTab == "coins" and pictures["assets/shovey/shop/missions.png"])
assert(pictures["assets/shovey/shop/coin-bag.png"] and pictures["assets/shovey/shop/coin-chest.png"])
view.scroll = 110
draw()
assert(view.shopTab == "coins")
activate("buy-hints-5")
assert(view.shopTab == "hints" and view.shopConfirm == 2 and labels["5 hints"] and labels["50"])
activate(copy("cancel"))
assert(view.scroll == 110 and #requests == 0)
activate(copy("coins"))
assert(labels["150 coins"] and labels["400 coins"] and labels["900 coins"]
  and labels["-6%"] and labels["-16%"])
assert(find("buy-coins-150") and find("buy-coins-400") and find("buy-coins-900"))
activate("buy-coins-150")
assert(view.shopConfirm == 1 and find(copy("confirm")) and #requests == 0)
activate(copy("cancel"))
assert(not view.shopConfirm and #requests == 0)
activate("buy-coins-150")
activate(back)
assert(view.page == "shop" and not view.shopConfirm and #requests == 0)
activate("buy-coins-150")
activate(copy("confirm"))
assert(requests[1] == "shovey-coins:1" and #requests == 1 and view.shopNotice == "purchase_pending")
draw(900, 500)
activate(copy("skins"))
activate(copy("buy"))
assert(view.shopConfirm == 1 and not wallet.owned(1))
activate(copy("confirm"))
assert(wallet.owned(1) and wallet.skin() == 1 and wallet.balance() == 400)

local atlas = json.decode(fixture.read("assets/shovey/sprites/atlas.json"))
local actor = { moves = 1, powers = 0, direction = 0 }
assert(board.PlayerSprite(actor, false, wallet.skin()) == "skin-1-player-left")
actor.powers, actor.direction = rules.SHOVEY_CHARGED, 3
assert(board.PlayerSprite(actor, true, wallet.skin()) == "skin-1-charged-down")
for skin = 1, 9 do
  local frames = skin > 7 and atlas.pages[1].frames or atlas.frames
  for _, kind in ipairs({ "player", "charged" }) do
    for _, direction in ipairs({ "left", "up", "right", "down" }) do
      local sprite = ("skin-%d-%s-%s"):format(skin, kind, direction)
      assert(frames["portrait/" .. sprite] and frames["landscape/" .. sprite])
    end
  end
end

draw(320, 568)
activate(copy("dew"))
activate(copy("buy_dew"))
assert(view.page == "profile" and overlay.section == "buy-dew")
assert(#view.targets == 1)
activate("close-dew")
assert(not overlay and view.page == "title" and #view.history == 0)
activate(stall)
activate("balance-dew")
view:back(); draw()
assert(not overlay and view.page == "title" and #view.history == 0)
activate(stall)
assert(not find(profile) and not find(trophy) and not pictures[profile] and not pictures[trophy])
units = -1
draw()
assert(view.shopDew == "0")
units = 0
draw()
assert(view.shopDew == "0")
activate(back)
assert(view.page == "title" and #view.history == 0)

day = -1
draw()
activate(missions)
assert(view.page == "rewards" and not find(copy("claim")) and labels[copy("chest_unavailable")])
day = 20000
draw()
assert(pictures["assets/shovey/shop/missions.png"] and not pictures["assets/shovey/shop/chest-open.png"])
assert(labels["Missions"] and labels["Log-in"] and #view.targets == 3 and view.scrollMax == 0)
assert(pictures["assets/shovey/shop/coins.png"] and pictures["assets/shovey/controls/hint.png"])
assert(pictures["assets/shovey/sprites/skin-8-player-down.png"] and labels["Meadow"] and not labels["Starlight"])
for index, prize in ipairs(chest.prizes) do
  assert(labels[string.format(copy("day"), index)] and labels[tostring(prize)])
end
store.writable = false
activate(copy("claim"))
assert(view.coins == 400 and labels[copy("chest_failed")] and find(copy("claim")))
store.writable = true
activate(copy("claim"))
assert(view.coins == 420 and not find(copy("claim")) and not chest.claim(day))
assert(labels[copy("claimed")] and pictures["assets/shovey/shop/chest-open.png"] and pictures["assets/shovey/shop/chest-closed.png"])
assert(labels[string.format(copy("reset"), "00:00:01")])
day, second = 20001, 0
draw(900, 500)
assert(labels[string.format(copy("reset"), "24:00:00")] and find(copy("claim")) and view.scrollMax == 0)
local stale = assert(find(copy("claim")))
day = 20002
stale.action()
assert(view.coins == 420 and wallet.hintBank() == 0)
draw(320, 568)
assert(chest.day(view.chest, day) == 1 and find(copy("claim")))
assert(not find(profile) and not find(trophy) and not pictures[profile] and not pictures[trophy])
activate(back)
assert(view.page == "title" and #view.history == 0)

activate(stall)
activate(copy("skins"))
assert(not labels["Meadow"] and not labels["Starlight"])
activate(text("shovey_hint"))
local bank, balance = wallet.hintBank(), wallet.balance()
assert(labels["1 hint"] and labels["5 hints"] and labels["10 hints"] and labels["-16%"] and labels["-25%"])
assert(find("buy-hints-1") and find("buy-hints-5") and find("buy-hints-10"))
activate("buy-hints-1")
activate(copy("cancel"))
assert(wallet.hintBank() == bank and wallet.balance() == balance)
draw(900, 500)
activate("buy-hints-5")
assert(labels["5 hints"] and labels["50"])
local confirmHints = assert(find(copy("confirm")))
activate(copy("confirm"))
confirmHints.action()
assert(wallet.hintBank() == bank + 5 and wallet.balance() == balance - 50 and #requests == 1)
activate(back)
activate(missions)
for date = 20002, 20008 do
  day = date
  draw()
  activate(copy("claim"))
end
assert(pictures["assets/shovey/shop/chest-open.png"] and not pictures["assets/shovey/shop/chest-closed.png"])
assert(labels["Meadow"] and not labels["Starlight"] and wallet.owned(8) and not wallet.owned(9))
day = 20009
draw()
assert(labels["Starlight"] and not labels["Meadow"])
activate(back)
activate(stall)
activate(copy("skins"))
assert(labels["Meadow"] and not labels["Starlight"])
view.scroll = view.scrollMax
draw()
activate(copy("wear"))
assert(wallet.skin() == 8 and view.skin == 8)
local function idleDraws()
  local read, reads, before = love.filesystem.read, 0, reports
  love.filesystem.read = function(name)
    if name:find("daily-chest", 1, true) then reads = reads + 1 end
    return read(name)
  end
  for _ = 1, 12 do draw() end
  love.filesystem.read = read
  print(view.page, "12 redraws, leaderboard attempts and chest reads", reports - before, reads)
  assert(reports == before and reads == 12 and view.skin == 8)
end
idleDraws()
activate(back)
activate(missions)
idleDraws()
store.ready = false
draw()
assert(not view.chest and view.skin == 0, "a failed read cannot reuse the previous chest")
store.ready = true
local prior = reports
shop.refresh(view)
assert(view.skin == 8 and reports == prior + 1, "a refresh must retry the unsaved skin")
activate(back)
local before = reports
draw()
assert(view.page == "title" and pictures["assets/shovey/shop/profile-skin-8-96.png"])
assert(reports == before, "drawing the title must not retry leaderboard writes")

local keys = { "shovey_hint", "shovey_hint_single", "shovey_hint_pack", "shovey_hint_loot", "shovey_chest_reminder" }
for key in ([=[confirm cancel wearing purchase_pending purchase_failed claim claimed today day reset chest_unavailable chest_failed chest_wait skin_default skin_ember
    skin_frost skin_berry skin_night skin_crystal skin_stone skin_gold skin_meadow skin_starlight login free owned locked wear buy dew buy_dew
    chest shop skins coins coins_pack]=]):gmatch("%S+") do
  keys[#keys + 1] = "shovey_shop_" .. key
end
for _, code in ipairs({ "cs", "de", "en", "es", "fr", "id", "it", "ja", "ko", "pt", "ru", "zh" }) do
  local document = fixture.read("src/locales/" .. code .. ".txt")
  for _, key in ipairs(keys) do
    local _, count = document:gsub("%[" .. key .. "%]", "")
    assert(count == 1 and document:match("%[" .. key .. "%]\n[^\n]+\n%-%-%-"), code .. " " .. key)
  end
end

print("Shop view: narrow and wide controls, purchase confirmation and cancel, exact navigation, daily claims, live Dew and both skin orientations passed")
os.exit(0)
