local json = require("./json")
local levels = require("./levels")
local replay = require("./level_replay")
local rules = require("./rules")
local official = require("./official_updates")
local sha256 = require("ziran/crypto/sha256").sha256

local live = { ID = "435c51fbedc3c928f54124560b46116a" }
local boardBytes = rules.SHOVEY_CELLS * 6
local chunkBytes = 49152
local baseKey, markKey = "live-campaign-base", "live-campaign-mark"
local documentLimit, routeLimit = 1048576, 8192
local chunks = 1 + math.floor((5 + levels.SHOVEY_LIVE_MAX * (boardBytes + routeLimit + 1)) / chunkBytes)

function live.new(campaign)
  return { shipped = campaign, campaign = campaign, base = sha256(table.concat(campaign.boards, "", 1, campaign.count)) }
end

function live.mark(text)
  local mark = 2166136261
  for first = 1, #text, 8192 do
    local chunk = string.sub(text, first, first + 8191)
    for index = 1, #chunk do
      local word = bit.bxor(mark, string.byte(chunk, index)) % 4294967296
      local high, low = math.floor(word / 65536), word % 65536
      mark = (low * 16777619 + high * 403 * 65536) % 4294967296
    end
  end
  return string.format("%.0f", mark)
end

local function cache(read)
  local parts = {}
  for index = 0, chunks - 1 do
    local part = read("live-campaign-" .. index) or ""
    if #part > chunkBytes then return "" end
    parts[#parts + 1] = part
    if #part < chunkBytes then return table.concat(parts) end
  end
  return ""
end

local function install(state, boards, solutions)
  local count = #boards
  for number, board in ipairs(boards) do
    if official.isRetired(number, board) then boards[number] = state.shipped.boards[number] end
    if boards[number] == state.shipped.boards[number] then
      solutions[number] = state.shipped.solutions[number]
    end
  end
  for _, number in ipairs({ levels.SHOVEY_SECRET_UP, levels.SHOVEY_SECRET_DOWN, levels.CHEST_LEVEL }) do
    boards[number], solutions[number] = state.shipped.boards[number], state.shipped.solutions[number]
  end
  state.campaign = { boards = boards, solutions = solutions, count = count }
  state.loaded = true
end

function live.restore(state, read)
  if read(baseKey) ~= state.base then return false end
  local text = cache(read)
  local version = string.sub(text, 1, 2)
  if version ~= "L1" and version ~= "L2" and version ~= "L3" then return false end
  local header = version == "L1" and 4 or 5
  local countText = string.sub(text, 3, header)
  local count = string.match(countText, "^[0-9a-f]+$") and tonumber(countText, 16)
  if not count or count < state.shipped.count or count > levels.SHOVEY_LIVE_MAX or
    #text < header + count * boardBytes then return false end

  local boards, solutions = {}, {}
  local cursor = header + count * boardBytes + 1
  for number = 1, count do
    local start = header + (number - 1) * boardBytes + 1
    local board = string.sub(text, start, start + boardBytes - 1)
    if string.find(board, "[^0-9a-f]") then return false end
    boards[number] = board
    if version == "L3" then
      local stop = string.find(text, "\n", cursor, true)
      if not stop or stop - cursor > routeLimit then return false end
      local route = string.sub(text, cursor, stop - 1)
      if string.find(route, "[^0-3ft]") then return false end
      if route ~= "" then solutions[number] = route end
      cursor = stop + 1
    end
  end
  if cursor ~= #text + 1 then return false end
  install(state, boards, solutions)
  return true
end

function live.checked(state, mark, read)
  if not state.loaded or mark ~= read(markKey) or read(baseKey) ~= state.base then return false end
  -- Board-only caches must revalidate the publication to recover its proofs.
  for number = 1, state.campaign.count do
    if (state.campaign.solutions[number] or "") == "" then return false end
  end
  return true
end

function live.persist(state, compact, mark, read, write)
  if #compact >= chunkBytes * chunks then return false end
  if read(baseKey) ~= state.base or cache(read) ~= compact then
    -- Publish the base marker only after every chunk was written successfully.
    if not write(baseKey, "") then return false end
    for index = 0, math.floor(#compact / chunkBytes) do
      local start = index * chunkBytes + 1
      if not write("live-campaign-" .. index, string.sub(compact, start, start + chunkBytes - 1)) then return false end
    end
    if not write(baseKey, state.base) then return false end
  end
  return write(markKey, mark)
end

function live.begin(state, document)
  state.pending = nil
  if #document > documentLimit then return false end
  local ok, read = pcall(json.arrayItems, document, "levels")
  if not ok then return false end
  state.pending = { read = read, boards = {}, solutions = {} }
  return true
end

local function commit(state, minimum)
  local pending = state.pending
  state.pending = nil
  if #pending.boards < minimum then return 0 end
  -- Commit the routes with their boards under the same cache marker. Shipped
  -- boards get their routes from the installed edition, as in older caches.
  local routes = {}
  for number, board in ipairs(pending.boards) do
    routes[number] = board == state.shipped.boards[number] and "" or pending.solutions[number] or ""
  end
  local compact = "L3" .. string.format("%03x", #pending.boards) .. table.concat(pending.boards) ..
    table.concat(routes, "\n") .. "\n"
  install(state, pending.boards, pending.solutions)
  return 1, compact
end

local function stage(state, pending)
  local readOk, entry = pcall(pending.read)
  if readOk and entry == nil then return commit(state, state.shipped.count) end
  local number = #pending.boards + 1
  if not readOk or type(entry) ~= "table" or entry.number ~= number or number > levels.SHOVEY_LIVE_MAX or
    type(entry.tiles) ~= "table" or type(entry.decorations) ~= "table" then
    return commit(state, state.campaign.count)
  end

  -- The publisher sends the old-engine-compatible layers at the top level.
  local ok, board, route = pcall(levels.LevelData, {
    cells = entry.cells, tiles = entry.tiles, decorations = entry.decorations, solution = entry.solution,
  })
  if not ok then return commit(state, state.campaign.count) end
  if official.isRetired(number, board) or (board == state.campaign.boards[number] and
    (state.campaign.solutions[number] or "") ~= "") then
    pending.boards[number], pending.solutions[number] = board, state.campaign.solutions[number]
    return -1
  end

  local game = {}
  if type(route) ~= "string" or #route == 0 or #route > routeLimit or not rules.ShoveyLoadData(game, 1, board) then
    return commit(state, state.campaign.count)
  end
  pending.game, pending.board, pending.route, pending.at = game, board, route, 1
end

function live.step(state, moves)
  local pending = state.pending
  if not pending then return 0 end
  if not pending.game then
    local status, compact = stage(state, pending)
    if status then return status, compact end
  end

  local game, route = pending.game, pending.route
  for at = pending.at, math.min(pending.at + moves - 1, #route) do
    local letter = string.sub(route, at, at)
    if game.won or game.lost or not string.find("0123ft", letter, 1, true) then return commit(state, state.campaign.count) end
    replay.action(game, letter)
    pending.at = at + 1
  end
  if pending.at > #route then
    if not game.won or game.lost then return commit(state, state.campaign.count) end
    local number = #pending.boards + 1
    pending.boards[number], pending.solutions[number] = pending.board, pending.route
    pending.game, pending.board, pending.route, pending.at = nil, nil, nil, nil
  end
  return -1
end

return live
