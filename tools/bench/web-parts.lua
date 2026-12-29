-- Print where each frame of the player goes. Build for the web and open it with
-- web-frames.mjs, which shows the lines that start with "parts".
require("../../conf")
require("../../main")
local player = require("../../game/player")
local clock = love.timer.getTime
local spent, calls, order = {}, {}, {}
local function add(name, seconds)
  if not spent[name] then spent[name], calls[name], order[#order + 1] = 0, 0, name end
  spent[name], calls[name] = spent[name] + seconds, calls[name] + 1
end
local function watch(label, module, names)
  for _, name in ipairs(names) do
    local original = module[name]
    if original then
      module[name] = function(...)
        local start = clock()
        local a, b, c, d = original(...)
        add(label .. "." .. name, clock() - start)
        return a, b, c, d
      end
    end
  end
end
watch("file", love.filesystem, { "read", "write", "flush", "getInfo", "isReady" })
watch("account", require("../../game/profile/account"), { "background", "pump", "records", "completions", "achievements", "progress", "coins", "best", "scores" })
watch("collectibles", require("../../game/shop/collectibles"), { "pump" })
watch("achievements", require("../../game/profile/achievements"), { "pump" })
watch("coinRecords", require("../../game/shop/coin_records"), { "pump" })
watch("joined", require("../../game/profile/joined_account"), { "pump" })
watch("pendingWins", require("../../game/profile/pending_wins"), { "pump" })
watch("levelResults", require("../../game/profile/level_results"), { "retry" })
watch("bestMoves", require("../../game/profile/best_moves"), { "pump" })
watch("wallet", require("../../game/shop/shop_state"), { "pump", "refresh", "dewBalance" })
watch("rewards", require("../../game/shop/rewards"), { "pump", "offer" })
watch("shared", require("../../game/profile/shared_progress"), { "pump", "restore" })
watch("replay", require("../../game/puzzle/level_replay"), { "frames" })
watch("board", require("../../game/play/shovey_board"), { "afterMove", "layers", "draw", "drawBoard" })
watch("play", require("../../game/play/shovey_view"), { "act", "update", "save", "saveStep", "draw" })
watch("guide", require("../../game/guide/guide_view"), { "prepare", "observe", "draw" })
watch("title", require("../../game/ui/title"), { "draw" })
watch("theme", require("../../game/ui/shovey_theme"), { "text", "art", "box", "picture" })
watch("love", love, { "update", "draw" })
watch("gpu", love.graphics, { "draw", "print", "printf", "circle", "rectangle", "newCanvas", "newImage", "newFont", "newText", "present" })
local update, frames, since = love.update, 0, clock()
function love.update(dt)
  update(dt)
  frames = frames + 1
  local now = clock()
  if now - since < 2 then return end
  table.sort(order, function(a, b) return spent[a] > spent[b] end)
  print("parts", player.page or "?", "frames", frames, "ms/frame", string.format("%.2f", (now - since) * 1000 / frames))
  for i = 1, math.min(#order, 22) do
    local name = order[i]
    if spent[name] * 1000 / frames < 0.05 then break end
    print(string.format("parts   %-24s %7.2f ms  %6.1f calls", name, spent[name] * 1000 / frames, calls[name] / frames))
  end
  spent, calls, order, frames, since = {}, {}, {}, 0, clock()
end
