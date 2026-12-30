require("../conf")
require("../main")
local player = require("../game/player")
local android = love.system.getOS() == "Android"
if not android then player:installEditor(require("../game/editor/editor_view")) end
local theme = require("../game/ui/shovey_theme")
local catalog = require("../game/i18n/catalogs").catalog
local accessibility = require("./web_player_accessibility")
local pip = require("../game/guide/guide_view")
local json = require("../game/puzzle/json")
local dialogs = not android and require("./dialog_states")

local tour = require("./catalog_tour")
local draw, text, renderArt = love.draw, theme.text, theme.art
local drawStar, stars = theme.star, {}
local atlasDraws, drewPlayer = 0, false
if android then
  local keypressed = love.keypressed
  function love.keypressed(key, ...)
    if key == "t" and player.page == "levels" then tour.start(player); return end
    return keypressed(key, ...)
  end
  local atlas = require("../game/ui/sprite_atlas")
  local drawSprite = atlas.draw
  function atlas.draw(sheet, name, ...)
    atlasDraws = atlasDraws + 1
    if name:find("player-", 1, true) or name:find("charged-", 1, true) then drewPlayer = true end
    return drawSprite(sheet, name, ...)
  end
end
local labels, textBounds, art, artBounds, previous, verifiedPreloads = {}, {}, {}, {}, nil, nil
local covered, fields = 0, {}
local function quote(value)
  return '"' .. tostring(value):gsub('[%z\1-\31\\"]', function(char)
    return string.format("\\u%04x", string.byte(char))
  end) .. '"'
end

-- Locked cards batch their numbers directly through the font renderer.
local printf = love.graphics.printf
function love.graphics.printf(value, ...)
  if player.page == "levels" and tostring(value):match("^%d+$") then
    labels[#labels + 1] = quote(value)
  end
  return printf(value, ...)
end

function theme.text(label, x, y, w, h, ...)
  labels[#labels + 1] = quote(label)
  textBounds[#textBounds + 1] = ('{"label":%s,"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f}'):format(quote(label), x, y, w, h)
  return text(label, x, y, w, h, ...)
end

-- A dimmed page lies under a dialog: only what comes after it is to be read.
local box = theme.box
function theme.box(x, y, w, h, fill, edge, radius, opacity)
  if x == 0 and y == 0 and w == player.width and h == player.height and opacity then covered = #textBounds end
  return box(x, y, w, h, fill, edge, radius, opacity)
end

if not android then
  local fieldView = require("../game/editor/field_view")
  local drawField = fieldView.draw
  function fieldView.draw(view, value, x, y, w, h, ...)
    fields[#fields + 1] = ('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f}'):format(x, y, w, h)
    return drawField(view, value, x, y, w, h, ...)
  end
end

function theme.art(path, x, y, w, h, ...)
  art[#art + 1] = quote(path)
  artBounds[#artBounds + 1] = ('{"path":%s,"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f}'):format(quote(path), x, y, w, h)
  return renderArt(path, x, y, w, h, ...)
end

function theme.star(x, y, radius, earned)
  stars[#stars + 1] = ('{"x":%.2f,"y":%.2f,"earned":%s}'):format(x, y, tostring(earned))
  return drawStar(x, y, radius, earned)
end

-- The title's buttons are painted once and drawn from a picture afterwards.
-- Record what it contains when it is painted, before any dialogs draw, and
-- report it whenever the same picture is drawn again.
local drawImage = love.graphics.draw
local reported
local function append(dest, source)
  for _, value in ipairs(source) do dest[#dest + 1] = value end
  return dest
end

-- Pictures from theme.picture report what they contain in the same way.
local paintPicture, pictures, frameNumber = theme.picture, setmetatable({}, { __mode = "k" }), 0
function theme.picture(width, height, paint)
  local seen = { labels = #labels, art = #art }
  local image = paintPicture(width, height, paint)
  if type(image) ~= "function" then
    pictures[image] = { frame = frameNumber, labels = { unpack(labels, seen.labels + 1) }, art = { unpack(art, seen.art + 1) } }
  end
  return image
end
function love.graphics.draw(image, ...)
  local picture = pictures[image]
  if picture and picture.frame ~= frameNumber then
    append(labels, picture.labels)
    append(art, picture.art)
  end
  local kept = player.titleButtons
  if kept and image ~= kept.image then kept = nil end
  if kept and reported ~= kept then
    reported = kept
    local saved = kept.probe
    -- The title paints new targets together with new buttons.
    if saved and saved.targets == kept.targets then
      append(labels, saved.labels)
      append(textBounds, saved.text)
      append(art, saved.art)
      append(artBounds, saved.bounds)
      append(stars, saved.stars)
    else
      kept.probe = { targets = kept.targets, labels = append({}, labels), text = append({}, textBounds),
        art = append({}, art), bounds = append({}, artBounds), stars = append({}, stars) }
    end
  end
  return drawImage(image, ...)
end

-- What all results share is painted ahead once, the card of each win before it
-- shows, and its score when it has settled. Report those words with every picture.
local result = require("../game/play/result_view")
local prepareShared, prepareResult, drawResult = result.prepareShared, result.prepare, result.draw
local function record(owner, words, bounds, pieces)
  local probe = owner.probe or { labels = {}, text = {}, art = {} }
  owner.probe = probe
  append(probe.labels, { unpack(labels, words + 1) })
  append(probe.text, { unpack(textBounds, bounds + 1) })
  append(probe.art, { unpack(art, pieces + 1) })
end
function result.prepareShared(view)
  local words, bounds, pieces = #labels, #textBounds, #art
  local answer = prepareShared(view)
  record(view.resultPieces, words, bounds, pieces)
  return answer
end
function result.prepare(view)
  local words, bounds, pieces, before = #labels, #textBounds, #art, view.resultCard
  local answer = prepareResult(view)
  if view.resultCard ~= before then record(view.resultCard, words, bounds, pieces) end
  return answer
end
function result.draw(view)
  while not result.prepare(view) do end
  local card = view.resultCard
  local words, bounds, pieces, settled = #labels, #textBounds, #art, card.settled
  drawResult(view)
  if card.settled ~= settled then record(card, words, bounds, pieces) end
  for _, owner in ipairs({ view.resultPieces, card }) do
    append(labels, owner.probe.labels)
    append(textBounds, owner.probe.text)
    append(art, owner.probe.art)
  end
end

function love.draw()
  reported, frameNumber = nil, frameNumber + 1
  labels, textBounds, art, artBounds = {}, {}, {}, {}
  stars, covered, fields = {}, 0, {}
  atlasDraws, drewPlayer = 0, false
  -- The public web title has no editor cover. Only the probe can enter it directly.
  if not android and player.loaded and verifiedPreloads == nil and love.system.getURLParameter("test-editor") == "1" then
    player:open("editor")
  end
  if not android and player.page == "levels" and not tour.active and tour.checked == 0 and
      love.system.getURLParameter("test-catalog") == "1" then tour.start(player) end
  local shown = dialogs and dialogs.show()
  draw()
  if not player.loaded then return end
  if verifiedPreloads == nil then
    verifiedPreloads = 0
    if love.system.getURLParameter("test-preloads") ~= nil then
      for _, code in ipairs({ "en", "cs", "de", "es", "fr", "id", "it", "ja", "ko", "pt", "ru", "zh" }) do
        local font = theme.font(16, code)
        local labels = catalog(code, false) .. catalog(code, true) .. "·×…‹›←↑→↓⌃⌄□✓▾"
        assert(font:hasGlyphs((labels:gsub("%c", ""))), "Missing glyphs in " .. code)
      end
      local inventory = json.decode(assert(love.filesystem.read("test-asset-hashes.json")))
      assert(#inventory > 0, "Empty package inventory")
      for _, entry in ipairs(inventory) do
        local bytes, size = love.filesystem.read(entry.path)
        assert(size == entry.bytes and accessibility.sha256(bytes) == entry.sha256,
          "Preloaded asset differs from its source: " .. entry.path)
      end
      verifiedPreloads = #inventory
    end
  end
  local targets = {}
  for _, target in ipairs(player.targets) do
    targets[#targets + 1] = ('{"id":%s,"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,' ..
      '"rawX":%.2f,"rawY":%.2f,"rawW":%.2f,"rawH":%.2f,"visible":%s}'):format(
      quote(target.id), target.left, target.top, target.right - target.left, target.bottom - target.top,
      target.x, target.y, target.width, target.height,
      tostring(target.left == target.x and target.top == target.y and target.right == target.x + target.width and
        target.bottom == target.y + target.height))
  end
  local editor = player.editor
  local grid = (player.page == "editor_edit" or player.page == "editor_test") and editor and editor.grid or player.grid
  local bounds = grid and ('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"wide":%s}'):format(
    grid.x, grid.y, grid.columns * grid.cell, grid.rows * grid.cell, tostring(grid.landscape)) or "null"
  local pad = player.pad and player.padBounds
  local padBounds = pad and ('{"x":%.2f,"y":%.2f,"size":%.2f}'):format(pad.x, pad.y, pad.size) or "null"
  local updates = player.campaignUpdates
  local campaignReady = updates.done and not updates.live.pending and not updates.compact
  local profileFrame = "null"
  if player.page == "profile" then
    local x, y, w, h = love.window.getSafeArea()
    profileFrame = ('{"x":%d,"y":%d,"w":%d,"h":%d}'):format(
      x, y, w, h)
  end
  local pointer = player.pointer and player.pointer.target
  local mouse = ('{"x":%s,"y":%s,"target":%s}'):format(tostring(player.mouseX or -1), tostring(player.mouseY or -1), quote(pointer and pointer.id or ""))
  local snapshot = ('{"page":%s,"level":%d,"count":%d,"moves":%d,"cell":%d,"topic":%d,"w":%d,"h":%d,"mouse":%s,'):format(
    quote(player.page), player.game.level, player.campaign.count, player.game.moves, player.game.player,
    pip.active(player) and player.guide.next or -1, player.width, player.height, mouse) ..
    ('"grid":%s,"pad":%s,"labels":[%s],"text":[%s],"targets":[%s],"campaign":%s,"guide":%s,"campaignReady":%s,"saveRoot":%s,"art":[%s],"artBounds":[%s],"editorCell":%d,"preloads":%d,"profileFrame":%s,"profileControls":%s}'):format(
      bounds, padBounds, table.concat(labels, ","), table.concat(textBounds, ","), table.concat(targets, ","),
      quote(love.filesystem.read("local.campaign") or ""), quote(love.filesystem.read("local.guide.seen") or ""),
      tostring(not not campaignReady), quote(love.filesystem.getSaveDirectory()), table.concat(art, ","), table.concat(artBounds, ","),
      editor and editor.test and editor.test.game.player or -1, verifiedPreloads, profileFrame,
      player.page == "profile" and accessibility.controls() or "[]")
  snapshot = snapshot:sub(1, -2) .. ',"stars":[' .. table.concat(stars, ",") .. '],"shown":' .. quote(shown or "") ..
    ',"states":"' .. (dialogs and table.concat(dialogs.names, ",") or "") .. '","covered":' .. covered .. ',"fields":[' .. table.concat(fields, ",") .. ']}'
  if android then
    local x, y, w, h = love.window.getSafeArea()
    -- The static board layers use SpriteBatches instead of atlas.draw calls.
    if player.page == "play" and player.sheet.kept then
      for _, slot in ipairs(player.sheet.kept.batches) do
        for _, batch in pairs(slot) do atlasDraws = atlasDraws + batch:getCount() end
      end
    end
    local device = ('{"atlas":%d,"drewPlayer":%s,"sliding":%s,"safe":{"x":%d,"y":%d,"w":%d,"h":%d},'):format(
      atlasDraws, tostring(drewPlayer), tostring(player.slide ~= nil), x, y, w, h)
    snapshot = device .. snapshot:sub(2)
  end
  snapshot = snapshot:sub(1, -2) .. ',"checkedLevels":' .. tour.checked .. '}'
  if snapshot ~= previous then
    if android then
      assert(love.filesystem.write("test-frame.json", snapshot))
    else
      print("Shovey test frame " .. snapshot)
    end
    previous = snapshot
  end
  tour.step(player)
end
