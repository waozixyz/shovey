require("../conf")
require("../main")
local player = require("../game/player")
local theme = require("../game/ui/shovey_theme")
local accessibility = require("./web_player_accessibility")
local pip = require("../game/guide/guide_view")
local json = require("../game/puzzle/json")

local draw, text, renderArt = love.draw, theme.text, theme.art
local labels, art, previous, verifiedPreloads = {}, {}, nil, nil
local function quote(value)
  return '"' .. tostring(value):gsub('[%z\1-\31\\"]', function(char)
    return string.format("\\u%04x", string.byte(char))
  end) .. '"'
end

function theme.text(label, ...)
  labels[#labels + 1] = quote(label)
  return text(label, ...)
end

function theme.art(path, ...)
  art[#art + 1] = quote(path)
  return renderArt(path, ...)
end

function love.draw()
  labels, art = {}, {}
  draw()
  if not player.loaded then return end
  if verifiedPreloads == nil then
    verifiedPreloads = 0
    if love.system.getURLParameter("test-preloads") ~= nil then
      local inventory = json.decode(assert(love.filesystem.read("test-asset-hashes.json")))
      local hasMap = false
      for _, entry in ipairs(inventory) do
        local bytes, size = love.filesystem.read(entry.path)
        assert(size == entry.bytes and accessibility.sha256(bytes) == entry.sha256,
          "Preloaded asset differs from its source: " .. entry.path)
        if string.find(entry.path, "assets/shovey/world-map/", 1, true) == 1 then hasMap = true end
      end
      assert(hasMap, "Package inventory omitted the world map")
      verifiedPreloads = #inventory
    end
  end
  local targets = {}
  for _, target in ipairs(player.targets) do
    targets[#targets + 1] = ('{"id":%s,"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"visible":%s}'):format(
      quote(target.id), target.left, target.top, target.right - target.left, target.bottom - target.top,
      tostring(target.left == target.x and target.top == target.y and target.right == target.x + target.width and
        target.bottom == target.y + target.height))
  end
  local grid = player.grid
  local bounds = grid and ('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"wide":%s}'):format(
    grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell, tostring(grid.landscape)) or "null"
  local pad = player.pad and player.padBounds
  local padBounds = pad and ('{"x":%.2f,"y":%.2f,"size":%.2f}'):format(pad.x, pad.y, pad.size) or "null"
  local updates = player.campaignUpdates
  local campaignReady = updates.done and not updates.live.pending and not updates.compact
  local profileFrame = "null"
  if player.page == "profile" then
    local x, y, w, h = love.window.getSafeArea()
    local panelW, panelH = math.min(w - 32, 560), math.min(h - 32, 720)
    profileFrame = ('{"x":%d,"y":%d,"w":%d,"h":%d}'):format(
      x + math.floor((w - panelW) / 2) + 1, y + math.floor((h - panelH) / 2) + 52, panelW - 2, panelH - 66)
  end
  local snapshot = ('{"page":%s,"level":%d,"count":%d,"moves":%d,"cell":%d,"topic":%d,"w":%d,"h":%d,'):format(
    quote(player.page), player.game.level, player.campaign.count, player.game.moves, player.game.player,
    pip.active(player) and player.guide.next or -1, player.width, player.height) ..
    ('"grid":%s,"pad":%s,"labels":[%s],"targets":[%s],"campaign":%s,"guide":%s,"campaignReady":%s,"saveRoot":%s,"art":[%s],"preloads":%d,"profileFrame":%s,"profileControls":%s}'):format(
      bounds, padBounds, table.concat(labels, ","), table.concat(targets, ","),
      quote(love.filesystem.read("local.campaign") or ""), quote(love.filesystem.read("local.guide.seen") or ""),
      tostring(not not campaignReady), quote(love.filesystem.getSaveDirectory()), table.concat(art, ","), verifiedPreloads, profileFrame,
      player.page == "profile" and accessibility.controls() or "[]")
  if snapshot ~= previous then
    print("Shovey test frame " .. snapshot)
    previous = snapshot
  end
end
