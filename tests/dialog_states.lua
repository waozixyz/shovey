-- Each page, dialog and card of the game by name, shown without playing up to it.
-- web_dialog_colors_test.mjs asks for them and fails when the game has one that is
-- missing here.
local player = require("../game/player")
local editor = require("../game/editor/editor_view")
local public = require("../game/editor/public_pages")
local engine = require("../game/puzzle/engine")
local theme = require("../game/ui/shovey_theme")
local text = require("../game/i18n/locales").text

local function board()
  player.controlsChosen, player.campaignUpdates.choice = true, "off"
  player.rewards.modal, player.history = nil, {}
  if player.page ~= "play" then
    -- As if the old page had already faded out.
    player.leaving = { page = player.page, color = theme.background }
    player:play(1)
  end
  player.page, player.game.won, player.game.lost = "play", false, false
  player.finaleDismissed = nil
  player.reward = nil
end

local function page(name)
  return function()
    board()
    player:open(name)
  end
end

local function reward(modal)
  return function()
    board()
    player.rewards.modal = modal
  end
end

local states = {
  title = function() board(); player.page = "title" end,
  play = board,
  achievements = page("achievements"),
  levels = page("levels"), collectibles = page("collectibles"), shop = page("shop"),
  rewards = page("rewards"), hints = page("hints"), settings = page("settings"),
  guide = page("guide"), editor = page("editor"), profile = page("profile"),
  ["levelUpdatesQuestion.draw"] = function() board(); player.campaignUpdates.choice = "" end,
  ["settings.choose"] = function() board(); player.offerControls, player.controlsChosen = true, false end,
  ["rewardCard.draw"] = reward({ reward = "chest" }),
  ["rewardCard.draw signin"] = reward({ reward = "chest", signin = true }),
  ["rewardCard.draw empty"] = reward({ reward = "chest", empty = true }),
  ["rewardCard.draw amount"] = reward({ reward = "campaign", amount = "0.5" }),
  ["rewardCard.draw failed"] = reward({ reward = "campaign", failed = true }),
  ["result.draw"] = function()
    board()
    player.game.won, player.wonAt, player.reward = true, player.now - 60, 5
    -- The card has come to rest.
    player.resultGame, player.resultAt, player.resultStarts = player.game, player.now - 60, nil
  end,
  ["pip.draw"] = function() board(); player.guide.next = 0 end,
  lost = function() board(); player.game.lost = true end,
}
-- The last level is home and the credits roll.
states["finale.draw"] = function()
  board()
  local last = {}
  assert(engine.ShoveyLoad(player.campaign, last, player.campaign.count))
  player.game, player.layers = last, nil
  player.finale = { wonAt = player.now - 60, endAt = player.now - 30 }
  player.game.won, player.finaleDismissed = true, true
end

local function shop(tab, confirm)
  return function()
    board()
    player.shopTab = tab
    player:open("shop")
    player.shopTab, player.shopConfirm = tab, confirm
  end
end

for _, tab in ipairs({ "skins", "coins", "dew", "hints" }) do states["shop " .. tab] = shop(tab) end
states["shop skins confirm"] = shop("skins", 1)
states["shop coins confirm"] = shop("coins", 1)
states["shop hints confirm"] = shop("hints", 1)

local function press(id)
  for _, target in ipairs(player.targets) do
    if target.id == id then return target.action() end
  end
  error("No control named " .. id)
end

function states.editor_levels() board(); player:open("editor"); player:open("editor_levels") end

function states.editor_edit()
  board()
  player:open("editor")
  player.targets = {}
  editor.home(player)
  press(text("editor_classic"))
end

function states.editor_test()
  states.editor_edit()
  player.targets = {}
  editor.draw(player)
  press(text("editor_play"))
end

function states.editor_hints() states.editor_test(); player:open("editor_hints") end

function states.editor_export()
  states.editor_levels()
  player.targets = {}
  editor.list(player)
  press(text("editor_export"))
end

for _, name in ipairs({ "collections", "explore", "import" }) do
  states["editor_" .. name] = function()
    board()
    player:open("editor")
    public.open(player, name)
  end
end

local names = {}
for name in pairs(states) do names[#names + 1] = name end
table.sort(names)

local shown
local function show()
  local name = love.system.getURLParameter("show")
  if not player.loaded or name == shown then return shown end
  shown = name
  if name then assert(states[name], "No dialog named " .. name)() end
  return shown
end

return { names = names, show = show }
