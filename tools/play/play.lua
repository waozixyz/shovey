-- shovey-play LIST ROUTES [LEVELS]
local data = require("../levels/authoring")
local commands = require("../levels/commands")
local rules = require("../../game/puzzle/rules")
local replay = require("../../game/puzzle/level_replay")
local atlas = require("../../game/ui/sprite_atlas")
local board = require("../../game/play/shovey_board")
local orientation = require("../../game/ui/orientation")

local args = commands.args()
assert(#args == 2 or #args == 3, "usage: shovey-play LIST ROUTES [LEVELS]")
local list = assert(data.read(args[1]), "cannot read the level list")
local directory = args[2]
local path = args[3] or (data.read("levels/classic.json") and "levels/classic.json" or "levels/approved.json")
local text = assert(data.read(path), "cannot read the Classic level file")
local boards = {}
if string.sub(path, -3) == ".zi" then
  -- Private reference collections used by the old route player are data.
  for number, hex in string.gmatch(text, 'number%s*==%s*(%d+)%s*{%s*return%s*"([0-9a-f]+)"') do
    number = tonumber(number)
    if not boards[number] and (#hex == 480 or #hex == 960 or #hex == 1440) then boards[number] = hex end
  end
else
  local campaign = assert(data.decode(text), "expected a Classic JSON level file")
  assert(campaign.edition == "classic" and type(campaign.levels) == "table", "expected a Classic level file")
  for number, entry in ipairs(campaign.levels) do boards[number] = data.entry(entry, true) end
end
local levels = {}
for line in string.gmatch(list, "[^\r\n]+") do
  local number = tonumber(string.match(line, "^classic (%d+)"))
  if number then
    local hex = assert(boards[number], "cannot read Classic level " .. number)
    levels[#levels + 1] = { number = number, hex = hex }
  end
end
assert(#levels > 0, "LIST names no boards")
assert(data.mkdir(directory .. "/classic") and data.mkdir(directory .. "/attempts"), "cannot create route directories")

local state = { route = "", buttons = {} }
local function routePath(index, attempt)
  return directory .. (attempt and "/attempts/classic-" or "/classic/") .. string.format("%03d.txt", levels[index].number)
end

local function nextUnsaved(index)
  for step = 1, #levels do
    local candidate = (index - 1 + step) % #levels + 1
    if not data.read(routePath(candidate, false)) then return candidate end
  end
  return index
end

local function keepAttempt()
  if not data.write(routePath(state.index, true), state.route) then state.failed = true end
end

local function verifyWin()
  local level = levels[state.index]
  if not data.wins(level.hex, 1, state.route) then state.failed = true; return end
  local path = routePath(state.index, false)
  local old = data.read(path)
  local oldRoute = old and string.match(old, "^([0123ft]+)")
  if not oldRoute or #state.route < #oldRoute or not data.wins(level.hex, 1, oldRoute) then
    if not data.write(path, state.route .. "\n", old) then state.failed = true; return end
  end
  state.solvedAt = love.timer.getTime()
end

local function open(index)
  state.index = (index - 1) % #levels + 1
  state.solvedAt, state.failed = nil, false
  state.route = string.sub(string.gsub(data.read(routePath(state.index, true)) or "", "[^0123ft]", ""), 1, data.routeLimit)
  state.game = data.run(levels[state.index].hex, 1, state.route)
  state.failed = not state.game
  if state.game and state.game.won then verifyWin() end
  state.lastTick = love.timer.getTime()
end

local function reset(route)
  state.route, state.solvedAt, state.failed = route, nil, false
  state.game = data.run(levels[state.index].hex, 1, state.route)
  keepAttempt()
end

local function record(action)
  if not state.game or state.game.won or state.game.lost or #state.route >= data.routeLimit then return end
  local accepted = replay.action(state.game, action)
  if action == "t" and not accepted then return end
  state.route = state.route .. action
  keepAttempt()
  if state.game.won then verifyWin() end
end

local function undo()
  local moves = string.gsub(state.route, "t+$", "")
  reset(string.sub(moves, 1, -2))
end

function love.load()
  love.window.setTitle("Shovey: levels to solve")
  love.window.setMode(1320, 900, { resizable = true, minwidth = 820, minheight = 480 })
  love.filesystem.mountFullPath(love.filesystem.getWorkingDirectory(), "")
  state.atlas = atlas.load()
  state.titleFont = love.graphics.newFont(20)
  state.font = love.graphics.newFont(15)
  open(nextUnsaved(#levels))
end

local directions = { left = 0, a = 0, up = 1, w = 1, right = 2, d = 2, down = 3, s = 3 }
function love.keypressed(key)
  if directions[key] then record(tostring(directions[key]))
  elseif key == "space" then record("f")
  elseif key == "z" or key == "backspace" then undo()
  elseif key == "r" then reset("")
  elseif key == "n" then open(state.index + 1)
  elseif key == "p" then open(state.index - 1)
  end
end

function love.update()
  local now = love.timer.getTime()
  if state.game and now - state.lastTick >= 1 then
    state.lastTick = now
    for at = 0, 239 do
      if state.game.ground[at] == 29 then record("t"); break end
    end
  end
  if state.solvedAt and now - state.solvedAt >= 2 then
    local nextLevel = nextUnsaved(state.index)
    if nextLevel ~= state.index then open(nextLevel) end
  end
end

local function button(x, width, text, action)
  local graphics = love.graphics
  graphics.setColor(0.18, 0.23, 0.22)
  graphics.rectangle("fill", x, 8, width, 39, 5)
  graphics.setColor(0.93, 0.96, 0.94)
  graphics.printf(text, x, 19, width, "center")
  state.buttons[#state.buttons + 1] = { x = x, width = width, action = action }
end

function love.mousepressed(x, y, mouse)
  if mouse ~= 1 or y < 8 or y > 47 then return end
  for _, control in ipairs(state.buttons) do
    if x >= control.x and x <= control.x + control.width then control.action(); return end
  end
end

function love.draw()
  local graphics = love.graphics
  local width, height = graphics.getDimensions()
  graphics.clear(0.08, 0.105, 0.10)
  graphics.setColor(0.93, 0.96, 0.94)
  graphics.setFont(state.titleFont)
  local solved = 0
  for index = 1, #levels do if data.read(routePath(index, false)) then solved = solved + 1 end end
  graphics.print(string.format("Classic level %d    %d of %d    solved by you %d", levels[state.index].number,
    state.index, #levels, solved), 12, 16)
  graphics.setFont(state.font)
  state.buttons = {}
  button(width - 456, 104, "Undo (Z)", undo)
  button(width - 346, 112, "Restart (R)", function() reset("") end)
  button(width - 222, 104, "Previous", function() open(state.index - 1) end)
  button(width - 112, 104, "Next", function() open(state.index + 1) end)
  local status
  if state.failed then status = "The board or its saved attempt could not be checked."
  elseif state.solvedAt then status = "Solved and verified by the engine. Route saved."
  elseif state.game.lost then status = "Shovey lost. Z undoes the last move. R restarts."
  else
    status = string.format("%d still to do    %d actions", rules.ShoveyRemaining(state.game), #state.route)
    if data.read(routePath(state.index, false)) then status = status .. "    already solved" end
  end
  graphics.print(status, 12, 57)
  graphics.print("Arrows or WASD move    Space throws    Z undoes    R restarts    N / P changes level", 12, height - 28)
  if state.game then
    local areaWidth, areaHeight = width - 16, height - 124
    local landscape = orientation.BoardLandscape(areaWidth, areaHeight)
    local grid = board.layout(8, 84, areaWidth, areaHeight, landscape, true)
    local now = love.timer.getTime()
    board.draw(state.atlas, state.game, grid, board.layers(state.game, now, landscape), nil, true, now)
  end
end
