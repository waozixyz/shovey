local fixture = require("./test_support")
local rules = require("../game/puzzle/rules")
local engine = require("../game/puzzle/engine")
local levels = require("../game/puzzle/levels")
local replay = require("../game/puzzle/level_replay")
local progress = require("../game/profile/progress")
local secret = require("../game/play/secret_travel")
local play = require("../game/play/shovey_view")
local private = io.open("levels/secret.json", "rb")
local campaign = fixture.campaign(private and private:read("*a"))
if private then private:close() end
local width, room = rules.SHOVEY_WIDTH, levels.CHEST_LEVEL
local entry, parentLevel, chest = secret.CHEST_ENTRY_CELL, secret.CHEST_PARENT_LEVEL, secret.CHEST_CELL
local discoveries = {}
love = { filesystem = { write = function(name, value) discoveries[name] = value; return true end } }
local function load(level)
  local game = {}
  assert(engine.ShoveyLoad(campaign, game, level), "load level " .. level)
  return game
end

assert(room == 1003 and parentLevel == 29 and chest == 124 and campaign.count == 175)
local coast = load(parentLevel)
local approach = "00000333313233303233311112230103333311112223001033333300100010t"
local reached = false
for at = 1, #approach do
  replay.action(coast, string.sub(approach, at, at))
  local probe = rules.ShoveyCopy(coast)
  if probe.player % width == 1 then rules.ShoveyMove(probe, 0) end
  local beach = secret.edge(campaign, probe, nil, 0)
  if beach and beach.level == room then reached = true; break end
end
assert(reached, "the real campaign route reaches the hidden beach")

for row = 5, 13 do
  local parent = load(parentLevel)
  parent.player, parent.moves, parent.keys, parent.direction = row * width, 17, 2, 0
  parent.objects[58] = 0
  local saved = engine.ShoveySave(campaign, parent)
  local beach = assert(secret.edge(campaign, parent, nil, 0), "no entry at row " .. row)
  assert(beach.level == room and beach.player == entry and beach.ground[chest] == 0 and beach.tiles[chest] == 78)
  assert(secret.key(beach.level) == "local.secret29a")
  for at = 0, rules.SHOVEY_CELLS - 1 do
    local y = math.floor(at / width)
    if at % width == 0 or y == 0 or y == 19 then
      assert(not rules.ShoveyFloorAllows(beach, at, 10), "cove is enclosed")
    end
  end
  local touched, solution = false, campaign.solutions[room]
  for at = 1, #solution do
    assert(replay.action(beach, string.sub(solution, at, at)))
    touched = touched or beach.player == chest
  end
  assert(beach.won and touched and beach.ground[126] == rules.SHOVEY_FLOATING_CRATE, "the room route reaches the chest and wins")
  local earned = progress.ShoveyProgressNew()
  progress.ShoveyRecordWin(campaign, earned, beach)
  assert(earned.unlocked == 1 and not next(earned.completed), "secret wins never earn campaign progress")
  beach = assert(secret.edge(campaign, parent, nil, 0))
  beach.player = 11 + 7 * width
  assert(not secret.edge(campaign, beach, parent, 2), "the wrong part of the edge stays closed")
  beach.player = entry
  local returned = assert(secret.edge(campaign, beach, parent, 2))
  assert(not secret.key(returned.level) and engine.ShoveySave(campaign, returned) == saved,
    "return through the entry preserves exact campaign position")
end

local parent = load(parentLevel)
assert(not secret.edge(campaign, parent, nil, 0), "starting position is not an edge")
for _, at in ipairs({ 0, 14 * width }) do
  parent.player = at
  assert(not secret.edge(campaign, parent, nil, 0), "ordinary edges are not entrances")
end
parent.level, parent.tiles[parent.player], parent.ground[parent.player] = 28, 78, 0
assert(not secret.edge(campaign, parent, nil, 0), "the entrance belongs to level 29")
parent = load(parentLevel)
parent.player, parent.won = 9 * width, true
assert(not secret.edge(campaign, parent, nil, 0), "a won board cannot open a room")
parent.won, parent.lost = false, true
assert(not secret.edge(campaign, parent, nil, 0), "a lost board cannot open a room")

for side = 1, 2 do
  parent = load(campaign.count)
  parent.player = side == 1 and 119 or 108
  local direction = side == 1 and 2 or 0
  local beach = secret.edge(campaign, parent, nil, direction)
  if private then
    local level, record = 1000 + side, side == 1 and "local.secret175a" or "local.secret175b"
    assert(beach and beach.level == level and secret.key(beach.level) == record)
    assert(secret.edge(campaign, beach, parent, (direction + 2) % 4) == parent)
    local view = { game = parent, campaign = campaign, now = 0, page = "play" }
    play.act(view, direction)
    assert(discoveries[record] == "1" and view.secretParent == parent and view.game.level == level)
    view.edge = nil
    play.act(view, (direction + 2) % 4)
    assert(view.game == parent and not view.secretParent)

    local authored, solution = load(level), campaign.solutions[level]
    assert(#solution == (side == 1 and 71 or 57))
    for action in solution:gmatch(".") do assert(replay.action(authored, action)) end
    assert(authored.won and not authored.lost)
    local earned = progress.ShoveyProgressNew()
    progress.ShoveyRecordWin(campaign, earned, authored)
    assert(earned.unlocked == 1 and not next(earned.completed))
  else
    assert(not beach, "private rooms are absent in the public campaign")
  end
end
if private then print("Secret travel: both original private 175 rooms, their route proofs, and discovery records passed") end
print("Secret travel: real approach, all nine entries, chest route, exact exit, invalid edges and campaign isolation passed")
os.exit(0)
