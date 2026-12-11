local rules = require("../puzzle/rules")
local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local secret = { CHEST_CELL = 124, CHEST_ENTRY_CELL = 119, CHEST_PARENT_LEVEL = 29 }
local keys = {
  [levels.CHEST_LEVEL] = "local.secret29a",
  [levels.SHOVEY_SECRET_UP] = "local.secret175a",
  [levels.SHOVEY_SECRET_DOWN] = "local.secret175b",
}

function secret.key(level)
  return keys[level]
end

function secret.discovered(campaign, level, read)
  local key = keys[level]
  return key ~= nil and levels.ShoveyLevelData(campaign, level) ~= "" and read(key) == "1"
end

function secret.select(campaign, parent, level, read)
  if parent.level < 1 or parent.level > campaign.count or not secret.discovered(campaign, level, read) then return end
  local entry = level == levels.SHOVEY_SECRET_UP and 108 or secret.CHEST_ENTRY_CELL
  local direction = level == levels.SHOVEY_SECRET_UP and 2 or 0
  return secret.enter(campaign, parent, level, entry, direction)
end

function secret.enter(campaign, parent, level, entry, direction)
  if not keys[level] or keys[parent.level] then return nil end
  local game = {}
  if not engine.ShoveyLoad(campaign, game, level) or entry < 0 or entry >= rules.SHOVEY_CELLS or
    game.ground[entry] ~= 0 or game.objects[entry] ~= 0 then return nil end
  game.player, game.direction = entry, direction
  return game
end

function secret.edge(campaign, game, parent, direction)
  local at = game.player
  if game.won or game.lost or at < 0 or direction < 0 or direction > 3 or rules.ShoveyNeighbor(at, direction) >= 0 then return nil end
  if keys[game.level] then
    local back = game.level == levels.SHOVEY_SECRET_UP and 0 or 2
    if direction ~= back or (game.level == levels.CHEST_LEVEL and at ~= secret.CHEST_ENTRY_CELL) then return nil end
    return parent
  end
  local target, entry
  if game.level == secret.CHEST_PARENT_LEVEL and direction == 0 and game.tiles[at] == 78 and game.ground[at] == 0 then
    target, entry = levels.CHEST_LEVEL, secret.CHEST_ENTRY_CELL
  elseif game.level == campaign.count and direction == 2 then
    target, entry = levels.SHOVEY_SECRET_UP, at - rules.SHOVEY_WIDTH + 1
  elseif game.level == campaign.count and direction == 0 then
    target, entry = levels.SHOVEY_SECRET_DOWN, at + rules.SHOVEY_WIDTH - 1
  end
  if target then return secret.enter(campaign, game, target, entry, direction) end
end

return secret
