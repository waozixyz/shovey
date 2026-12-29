-- Exercise the player loop with each provider step exhausting its time slice.
local player = require("../game/player")
local update = love.update
local store = require("./shop_storage_fixture").new()
local fixture = require("./completion_path_fixture")
local host, polls, tick = fixture.new(), 0, 0
local account = require("../game/profile/account")
local shared = require("../game/profile/shared_progress")
local localRecords = require("../game/profile/local_records")
local pending = require("../game/profile/pending_wins")
love.timer = { getTime = function() tick = tick + 0.02; return tick end }
account.install({
  records = function()
    polls = polls + 1
    return '{"status":"done","game_progress":"account-v1","account":"local"}'
  end,
  completions = host.submit,
})
account.pump()
require("../game/i18n/locales").load()
player.loaded, player.page, player.mini, player.muted = true, "play", true, true
player.campaign = require("./test_support").campaign()
player.progress = require("../game/profile/progress").ShoveyProgressNew()
player.progressSession = shared.new("shovey.classic", localRecords.host())
assert(shared.openLocal(player.progressSession, ""))
player.achievements = require("../game/profile/achievements").new(localRecords.host())
player.levelResultsHost = localRecords.host()
player.coinRecords = require("../game/shop/coin_records").new(localRecords.host())
player.rewards = require("../game/shop/rewards").load()
player.now, player.tickAt, player.wonAt = 1, 10, 0
player.pendingWins = {}
host.defer = function(owner, request) return pending.add(player.pendingWins, owner, request) end
player.completionPath, player.game = fixture.win(host, 1, player.campaign.boards[1], player.campaign.solutions[1], "")
assert(player:earnedWin(""))
assert(player.completionPath:submit(player.game, true) == 1 and host.calls == 0)
local before = polls
update(1 / 60)
assert(polls == before and host.calls == 0, "profile work delayed the first result draw")
player.resultGame = player.game
update(1 / 60)
assert(polls > before and host.calls == 0, "all services ran in one slow frame")
for i = 1, 15 do update(1 / 60) end
assert(host.calls == 1 and host.submitted.actions == player.campaign.solutions[1])
assert(player.achievements.rows[1].awarded and player.walletOwner == store.owner)
player:resume()
assert(player.game.level == 2)
before = polls
update(1 / 60)
assert(not player.nextService and polls == before and host.calls == 1)
print("First result precedes sync, queued win and awards finish across slow frames, Next resumes play")
os.exit(0)
