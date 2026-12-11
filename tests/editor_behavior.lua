-- Exercise the editor's board format, rules, proof, and legacy records.
local fixture = require("./test_support")
local edit = require("../game/editor/edit")
local drafts = require("../game/editor/drafts")
local sharing = require("../game/editor/sharing")
local codec = require("../game/editor/codec")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local progress = require("../game/profile/progress")
local accountProgress = require("../game/profile/shared_progress")
local campaign = fixture.campaign()

local function load(board)
  local game = {}
  assert(rules.ShoveyLoadData(game, 1, edit.hex(board)))
  return game
end

local function roundTrip(board)
  local hex = edit.hex(board)
  assert(edit.hex(assert(edit.read(hex))) == hex)
  return load(board)
end

local function restore(game)
  local read = {}
  assert(engine.ShoveyRestore(campaign, read, engine.ShoveySave(campaign, game)))
  return read
end

local function tile(board, cell, material)
  return edit.paint(board, 256 + material, cell)
end

local function decoration(board, cell, material)
  return edit.paint(board, 512 + material, cell)
end

local board = edit.new()
assert(edit.player(board) == 54 and board.ground[186] == 7)
assert(edit.paint(board, 10, 30) and edit.player(board) == 30 and board.ground[54] == 0)
local players = 0
for _, kind in pairs(board.ground) do if kind == 10 then players = players + 1 end end
assert(players == 1)
assert(not edit.paint(board, 0, 30) and not edit.paint(board, 9, 30))
assert(not edit.paint(board, 9, 0) and not edit.paint(board, 0, 239) and board.ground[0] == 12)
assert(not edit.paint(board, 22, 51) and not edit.paint(board, 42, 51))
assert(not edit.paint(board, rules.SHOVEY_BOAT, 50))
assert(edit.paint(board, 9, 50) and not edit.paint(board, 9, 50))
assert(tile(board, 50, 77) and board.ground[50] == 9)
local before = edit.copy(board)
assert(tile(board, 50, 78) and before.tiles[50] == 77 and before.ground[50] == 9)
assert(edit.paint(before, 0, 50) and before.tiles[50] == 77)
assert(tile(board, 186, 78) and decoration(board, 186, 57) and board.ground[186] == 7)
local game = roundTrip(board)
assert(game.tiles[186] == 78 and game.ground[186] == 7 and restore(game).decorations[186] == 57)

local barrels = edit.new()
assert(edit.paint(barrels, rules.SHOVEY_BARREL, 50) and barrels.ground[50] == rules.SHOVEY_BARREL)
assert(barrels.decorations[50] == 0)
barrels.decorations[51] = rules.SHOVEY_BARREL
assert(not edit.paint(barrels, 9, 51) and barrels.ground[51] == 0)
assert(edit.paint(barrels, 0, 51) and barrels.decorations[51] == 0)

local wall = edit.new()
assert(tile(wall, 50, 12) and edit.paint(wall, 71, 50))
assert(load(wall).ground[50] == rules.SHOVEY_CRACKED_WALL and load(wall).tiles[50] == 12)
assert(tile(wall, 50, 77) and load(wall).ground[50] == rules.SHOVEY_CRACKED_FLOOR)
assert(tile(wall, 50, 12) and edit.paint(wall, 9, 50) and wall.tiles[50] == 0)
assert(edit.paint(wall, rules.SHOVEY_FISH, 50) and wall.tiles[50] == 64)
assert(not tile(wall, 50, 77) and load(wall).ground[50] == rules.SHOVEY_FISH)
assert(edit.paint(wall, rules.SHOVEY_CRAB, 50) and wall.tiles[50] == 0)
assert(decoration(wall, 50, 57) and tile(wall, 50, rules.SHOVEY_PIT))
assert(wall.ground[50] == 0 and wall.decorations[50] == 0 and wall.tiles[50] == rules.SHOVEY_PIT)

for material = 99, 103 do
  local paving = edit.new()
  assert(tile(paving, 55, material) and tile(paving, 56, material) and edit.paint(paving, 9, 56))
  game = roundTrip(paving)
  assert(rules.ShoveyMove(game, 2) and game.player == 55)
  assert(rules.ShoveyMove(game, 2) and game.player == 56 and game.objects[57] == 9)
  local saved = restore(game)
  assert(saved.tiles[56] == material and saved.objects[57] == 9)
  assert(tile(paving, 56, 0) and paving.ground[56] == 9)
end
for _, material in ipairs({12, 14, 95, 96, 97, 98, 127, 128, 129, 130}) do
  local fitted = edit.new()
  assert(tile(fitted, 55, material) and edit.paint(fitted, rules.SHOVEY_DOOR, 55))
  game = roundTrip(fitted)
  assert(rules.ShoveyMove(game, 2) and game.ground[55] == rules.SHOVEY_DOOR_OPEN)
  assert(game.tiles[55] == material and rules.ShoveyCanEnter(game, 55, 9))
  local saved = restore(game)
  assert(saved.tiles[55] == material and saved.ground[55] == rules.SHOVEY_DOOR_OPEN)
  assert(edit.paint(fitted, 9, 55) and fitted.tiles[55] == 0)
end
for colour = 0, 3 do
  local open = edit.new()
  assert(edit.paint(open, rules.SHOVEY_OPEN_GATE + colour, 55))
  assert(rules.ShoveyGateOpen(roundTrip(open), 55))
end
for _, obstacle in ipairs({rules.SHOVEY_LANTERN, rules.SHOVEY_BOULDER}) do
  local blocked = edit.new()
  assert(tile(blocked, 55, 77) and decoration(blocked, 55, obstacle))
  assert(blocked.tiles[55] == 77 and not edit.paint(blocked, 9, 55))
  game = load(blocked)
  assert(not rules.ShoveyMove(game, 2) and restore(game).decorations[55] == obstacle)
  assert(decoration(blocked, 55, 0) and edit.paint(blocked, 9, 55) and decoration(blocked, 56, obstacle))
  game = load(blocked)
  assert(not rules.ShoveyMove(game, 2) and game.objects[55] == 9)
end

local files = {}
love = { filesystem = {
  read = function(path) return files[path] end,
  write = function(path, value) files[path] = value; return true end,
  createDirectory = function(path) return path == "editor" end,
  remove = function(path) files[path] = nil; return true end,
} }
local catalog = drafts.load()
local plain = edit.new()
local first = assert(drafts.add(catalog, 12, plain))
local second = assert(drafts.add(catalog, 0, plain))
first.name, first.proof = 'My "best" level', "s"
second.name, second.author, second.proof, second.completed = "Ünïcødé — 島", "ada_1", "d", true
local winning = string.rep("3", 11)
assert(drafts.saveLevel(first, plain, winning) and drafts.saveLevel(second, plain, winning))
assert(drafts.saveIndex(catalog))
assert(files["editor/classic-1"] and files["editor/classic-levels"])
local index = drafts.load()
assert(index.next == 3 and #index.levels == 2 and index.levels[2].id == 2)
assert(index.levels[1].name == first.name and index.levels[1].from == 12 and index.levels[1].proof == "s")
assert(not index.levels[1].completed and index.levels[2].completed and index.levels[2].proof == "d")
assert(index.levels[2].name == second.name and index.levels[2].author == "ada_1")
assert(not drafts.readIndex("I1\nlevel x") and #drafts.readIndex("").levels == 0)
assert(drafts.name("two\nlines") == "two" and drafts.name(string.rep("é", 40)) == string.rep("é", 32))
local loaded, route = drafts.loadLevel(first)
assert(edit.hex(loaded) == edit.hex(plain) and route == winning and not drafts.readLevel("E1\nroute 0"))
local exported, count = drafts.export(catalog, function(level) return level.name end)
local document = assert(codec.read(exported))
assert(count == 2 and document.levels[1].number == 12 and document.levels[2].number == nil)
assert(document.levels[1].name == first.name and #document.levels[1].cells == 20 and #document.levels[2].cells == 20)
drafts.remove(catalog, first)
assert(#catalog.levels == 1 and catalog.levels[1].id == 2)

local shared = assert(sharing.document("Weekend «puzzles»", {
  sharing.level("First", plain, winning), sharing.level("Unproven", plain, "2"),
}))
assert(sharing.read(codec.read(codec.encode(shared))).title == "Weekend «puzzles»")
local work = assert(sharing.verify(shared, "owner"))
while not sharing.step(work, function(level, source)
  assert(level.name == "First" and edit.hex(source) == edit.hex(plain))
  return true
end, function() return "owner" end) do end
assert(work.added == 1 and work.refused == 1)
for _, field in ipairs({"format", "edition", "levels"}) do
  local copy = codec.read(codec.encode(shared))
  copy[field] = "invalid"
  assert(not sharing.read(copy))
end
assert(not sharing.board({ name = "Bad", cells = {"00"}, route = "2" }))

local state = progress.ShoveyProgressNew()
state.unlocked, state.completed[10] = 84, true
for level = 42, 70 do state.completed[level] = true end
game = {}
assert(engine.ShoveyLoad(campaign, game, 71))
local data = progress.ShoveyCampaignSave(campaign, state, game)
local restored = assert(progress.ShoveyCampaignRestore(campaign, data))
assert(restored.unlocked == 84 and restored.completed[10] and restored.completed[70])
assert(not restored.completed[1] and not restored.completed[71])
assert(not progress.ShoveyCampaignRestore(campaign, "malformed"))
local retired = accountProgress.empty("shovey.classic")
retired.unlocked, retired.completed = 33, string.rep("0", 9) .. "1" .. string.rep("0", 31) .. string.rep("1", 29)
assert(accountProgress.valid(retired, "shovey.classic"))
assert(not accountProgress.valid({ unlocked = 100 }, "shovey.classic"))
retired.unlocked = 2.5
assert(not accountProgress.valid(retired, "shovey.classic"))
retired.unlocked = 33
assert(accountProgress.restore(restored, retired, campaign.count) == false and restored.unlocked == 84)
retired.unlocked = 100
assert(accountProgress.restore(restored, retired, campaign.count) and restored.unlocked == 100)
retired.unlocked = 1000
assert(accountProgress.restore(restored, retired, campaign.count) and restored.unlocked == campaign.count)
assert(restored.completed[10] and restored.completed[70] and not restored.completed[71] and not restored.completed[1])
print("Editor: layers, blocking pieces, saves, legacy metadata, Unicode, export, shared proofs and sparse progress passed")
os.exit(0)
