local engine = require("../puzzle/engine")
local levels = require("../puzzle/levels")
local rules = require("../puzzle/rules")
local progress = {}
local marks = 1000

function progress.ShoveyProgressNew()
  return { unlocked = 1, completed = {} }
end

function progress.ShoveyLevelUnlocked(campaign, state, level)
  return level >= 1 and level <= campaign.count and
    (level <= state.unlocked or state.completed[level] or state.completed[level - 1] == true)
end

function progress.ShoveyHighestUnlocked(campaign, state)
  local highest = math.min(campaign.count, state.unlocked)
  for level, won in pairs(state.completed) do
    if won and level <= campaign.count and level >= highest then
      highest = math.min(campaign.count, level + 1)
    end
  end
  return highest
end

function progress.ShoveyRecordWin(campaign, state, game)
  if game.won and game.level <= campaign.count and progress.ShoveyLevelUnlocked(campaign, state, game.level) then
    if not state.completed[game.level] then
      state.completed[game.level] = true
      state.completedRevision = (state.completedRevision or 0) + 1
    end
  end
end

-- The checksum of DATA, or of its bytes FIRST to LAST after those before gave MARK.
function progress.checksum(data, mark, first, last)
  mark = mark or 2166136261
  for index = first or 1, last or #data do
    local word = bit.bxor(mark, string.byte(data, index)) % 4294967296
    local high = math.floor(word / 65536)
    local low = word % 65536
    mark = (low * 16777619 + high * 403 * 65536) % 4294967296
  end
  return mark
end

-- Keep the cache with its campaign. Editors can replace a board in place.
function progress.ShoveyBoardMark(campaign, level)
  local data = levels.ShoveyLevelData(campaign, level)
  if data == "" then return progress.checksum(data) end
  if not campaign.boardMarks then campaign.boardMarks = {} end
  local cached = campaign.boardMarks[level]
  if cached and cached.data == data then return cached.mark end
  local mark = progress.checksum(data)
  campaign.boardMarks[level] = { data = data, mark = mark }
  return mark
end

-- Only the player tracks writes through RecordWin and shared.restore.
-- Editors and other callers can mutate completed directly and omit cache.
local function campaignHeader(state, cache)
  if cache and cache.completed == state.completed and cache.revision == state.completedRevision and
      cache.unlocked == state.unlocked then return cache.header end
  local fields = { "C6", string.format("%04x", state.unlocked) }
  local last = 0
  for level, won in pairs(state.completed) do
    if won and level > last and level <= marks then last = level end
  end
  for level = 1, last do
    fields[level + 2] = state.completed[level] and "1" or "0"
  end
  fields[last + 3] = string.rep("0", marks - last)
  local header = table.concat(fields)
  if cache then
    cache.completed, cache.revision, cache.unlocked = state.completed, state.completedRevision, state.unlocked
    cache.header = header
  end
  return header
end

-- Works out the mark of a level's board 96 bytes at a time, before its first
-- save needs it. STATE keeps the place. Answers whether it is known.
function progress.ShoveyMarkPart(campaign, level, state)
  local data = levels.ShoveyLevelData(campaign, level)
  local cached = campaign.boardMarks and campaign.boardMarks[level]
  if data == "" or (cached and cached.data == data) then return true end
  local at = state.marked or 0
  local last = math.min(at + 96, #data)
  state.mark, state.marked = progress.checksum(data, state.mark, at + 1, last), last
  if last < #data then return false end
  campaign.boardMarks = campaign.boardMarks or {}
  campaign.boardMarks[level] = { data = data, mark = state.mark }
  return true
end

function progress.ShoveyCampaignSave(campaign, state, game, checkpoint, cache)
  return campaignHeader(state, cache) .. (checkpoint or engine.ShoveySave(campaign, game)) ..
    string.format("%08x", progress.ShoveyBoardMark(campaign, game.level))
end

function progress.ShoveyCampaignRestore(campaign, text)
  local version = string.sub(text, 1, 2)
  local sparse = version == "C6"
  local wide = sparse or version == "C5"
  local header = wide and 6 or 4
  local numberOfMarks = wide and marks or 175
  local start = header + numberOfMarks
  local marked = version ~= "C1"
  local length = #text - start - (marked and 8 or 0)
  if wide then
    if length ~= 1472 and length ~= 1952 and length ~= 2432 then
      return nil
    end
  elseif not (((version == "C1" or version == "C2") and length == 1472) or
    (version == "C3" and length == 1952) or (version == "C4" and length == 2432)) then
    return nil
  end
  local state = progress.ShoveyProgressNew()
  state.unlocked = 0
  for index = 3, header do
    local digit = rules.ShoveyDigit(string.byte(text, index))
    if digit < 0 then
      return nil
    end
    state.unlocked = state.unlocked * 16 + digit
  end
  if state.unlocked < 1 or state.unlocked > engine.ShoveyLevelLimit(campaign) then
    return nil
  end
  local completed = string.sub(text, header + 1, start)
  if string.find(completed, "[^01]") then return nil end
  local level = string.find(completed, "1", 1, true)
  while level do
    if not sparse and level >= state.unlocked then return nil end
    state.completed[level] = true
    level = string.find(completed, "1", level + 1, true)
  end

  local position = {}
  if not engine.ShoveyRestore(campaign, position, string.sub(text, start + 1, start + length)) then
    return nil
  end
  local level = position.level
  -- Preserve the current board in older saves with nonconsecutive clears.
  if sparse and level <= campaign.count and level > state.unlocked and
      not progress.ShoveyLevelUnlocked(campaign, state, level) and
      ((level == 24 and state.completed[18]) or (level == 28 and state.completed[23]) or
       (level == 71 and state.completed[63]) or (level == 73 and state.completed[70])) then
    state.unlocked = level
  end
  if level > state.unlocked and not progress.ShoveyLevelUnlocked(campaign, state, level) then
    if not sparse or not engine.ShoveyLoad(campaign, position, progress.ShoveyHighestUnlocked(campaign, state)) then
      return nil
    end
  elseif level > campaign.count then
    if not engine.ShoveyLoad(campaign, position, campaign.count) then
      return nil
    end
  elseif not marked or tonumber(string.sub(text, start + length + 1), 16) ~= progress.ShoveyBoardMark(campaign, level) then
    if not engine.ShoveyLoad(campaign, position, level) then
      return nil
    end
  end
  return state, position
end

function progress.load(campaign, read)
  local data = read("local.campaign")
  if not data or data == "" then
    data = read("campaign")
  end
  if data and data ~= "" then
    local state, game = progress.ShoveyCampaignRestore(campaign, data)
    if state then
      return state, game, game.level
    end
  end
  local game = {}
  local state = progress.ShoveyProgressNew()
  local position = read("position")
  if position and engine.ShoveyRestore(campaign, game, position) then
    state.unlocked = game.level
    progress.ShoveyRecordWin(campaign, state, game)
    return state, game, game.level
  end
  assert(engine.ShoveyLoad(campaign, game, 1))
  return state, game
end

return progress
