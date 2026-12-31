local rules = require("../puzzle/rules")
local atlas = require("../ui/sprite_atlas")
local board = require("./shovey_board")
local theme = require("../ui/shovey_theme")
local effects = {}
local neighbor = rules.ShoveyNeighbor
local flightStep, enemyFlight = 0.05, 0.24
local shockTime, impactTime, glideTime = 1.3, 0.46, 0.45
local pitColors = { 0xe24034, 0x3a6ee2, 0x42b44e, 0x40c8d6, 0xa85cd6, 0xf0c832 }
local durations = { pit = 0.4, blast = 0.64, burst = 0.36, charge = 0.65, stars = 0.55 }
local animalRandom = 2463534242

local function animalRoll()
  animalRandom = bit.bxor(animalRandom, bit.lshift(animalRandom, 13))
  animalRandom = bit.bxor(animalRandom, bit.rshift(animalRandom, 17))
  animalRandom = bit.bxor(animalRandom, bit.lshift(animalRandom, 5))
  return animalRandom % 4294967296
end

function effects.wander(state, game, now)
  if game.noAnimals or game.won or game.lost or game.level == game.finale_level then return state, false end
  -- No rolls or movement can occur before the earliest scheduled step.
  if state and state.animalGround == game.ground and state.nextAnimal and now < state.nextAnimal then
    return state, false
  end
  local moved, steps, earliest = false, nil, math.huge
  for at = 0, rules.SHOVEY_CELLS - 1 do
    if rules.ShoveyAnimal(game.ground[at]) then
      state = state or { list = {}, glides = {} }
      state.animalDue = state.animalDue or {}
      local due = state.animalDue[at]
      if not due then
        state.animalDue[at] = now + 0.2 + 1.4 * (animalRoll() % 1000) / 1000
      elseif now >= due then
        local to = rules.ShoveyAnimalStep(game, at, animalRoll())
        state.animalDue[at], state.glides[at] = nil, nil
        if to >= 0 then
          state.animalDue[to] = now + 0.5 + 1.5 * (animalRoll() % 1000) / 1000
          state.glides[to] = { from = at, start = now }
          steps = steps or {}
          moved, steps[to] = true, at
          due = state.animalDue[to]
        else
          -- Blocked animals roll a new deadline on the very next frame.
          due = now
        end
      end
      earliest = math.min(earliest, due or state.animalDue[at])
    end
  end
  if state then state.nextAnimal, state.animalGround = earliest, game.ground end
  return state, moved, steps
end

local function add(state, kind, at, start, extra)
  local list = state.list
  if #list >= 16 then table.remove(list, 1) end
  local entry = extra or {}
  entry.kind, entry.at, entry.start = kind, at, start
  entry.duration = entry.duration or durations[kind]
  list[#list + 1] = entry
end

function effects.record(state, before, game, now, changes)
  state = state or { list = {}, glides = {} }
  local player = game.player
  if before.player ~= player or game.teleports > before.teleports then state.portal = nil end
  if game.teleports > before.teleports then
    local entrance = neighbor(before.player, game.direction)
    if entrance >= 0 and (before.ground[entrance] == 8 or rules.ShoveyColorPortal(before.ground[entrance])) then
      state.portal = { at = entrance, start = now }
    end
  end
  if not game.lost and player >= 0 and bit.band(before.powers, rules.SHOVEY_CHARGED) == 0 and
    bit.band(game.powers, rules.SHOVEY_CHARGED) ~= 0 then
    add(state, "charge", player, now)
  end

  if player >= 0 and game.moves > before.moves then
    local piece = before.objects[player]
    local ahead = neighbor(player, game.direction)
    if ahead >= 0 and game.objects[ahead] == 0 then
      local pit = rules.ShoveyPitColor(game.ground[ahead])
      if pit > 0 and rules.ShoveyBallColor(piece) > 0 then
        add(state, "pit", ahead, now, { sprite = board.KindSprite(game, piece, -1, now, false), color = pitColors[pit] })
      elseif piece == 19 then
        local cells = { ahead }
        for side = 0, 3 do
          local at = neighbor(ahead, side)
          if at >= 0 and at ~= player and before.objects[at] == 19 and game.objects[at] == 0 then
            cells[#cells + 1] = at
          end
        end
        if #cells > 1 then add(state, "stars", ahead, now, { cells = cells }) end
      end
    end
    if bit.band(before.powers, rules.SHOVEY_AMMO) ~= 0 and bit.band(game.powers, rules.SHOVEY_AMMO) == 0 then
      local at, last, count = ahead, player, 0
      while at >= 0 and not rules.ShoveyShotStops(game, at) do
        if before.objects[at] == 28 then add(state, "burst", at, now + count * flightStep) end
        last, count = at, count + 1
        at = neighbor(at, game.direction)
      end
      add(state, "shot", player, now, { to = last, duration = flightStep * (count + 1) })
    end
  end

  -- Glides and blasts require a ground change. Fixed shooters can fire
  -- even on an otherwise unchanged board.
  local steady = before.ground == game.ground or (changes and changes.terrain == false)
  local shooters = (steady or (before.noAnimals and before.noCrackedWalls)) and before.shooters
  for index = 1, shooters and #shooters or rules.SHOVEY_CELLS do
    local at = shooters and string.byte(shooters, index) or index - 1
    local kind = game.ground[at]
    if before.ground[at] ~= kind then state.glides[at] = nil end
    if before.ground[at] == rules.SHOVEY_CRACKED_WALL and kind ~= rules.SHOVEY_CRACKED_WALL then
      add(state, "blast", at, now)
    elseif game.moves > before.moves and rules.ShoveyShooter(kind) and rules.ShoveyShooterPhase(game, at) == 0 then
      local direction = kind - rules.SHOVEY_SHOOTER_LEFT
      local next, last, cells = neighbor(at, direction), at, 0
      while next >= 0 and not rules.ShoveyEnemyShotStops(game, next) do
        last, cells = next, cells + 1
        if game.lost and next == player then
          state.impact = now + enemyFlight
          break
        end
        next = neighbor(next, direction)
      end
      add(state, "enemy", at, now, { to = last, cells = cells, duration = enemyFlight })
    elseif before.ground[at] ~= kind and rules.ShoveyAnimal(kind) and game.light_from[at] < 4 then
      local from = neighbor(at, (game.light_from[at] + 2) % 4)
      if from >= 0 and before.ground[from] == kind then state.glides[at] = { from = from, start = now } end
    end
  end
  if game.lost and not before.lost and player >= 0 and not state.impact then
    if rules.ShoveyDrop(game.ground[player]) then state.fall = now end
    if game.ground[player] == 27 then state.shock = now end
  end
  return state
end

function effects.active(state, now)
  if not state then return false end
  if state.fall and now < state.fall + 0.8 then return true end
  if state.impact and now < state.impact + impactTime then return true end
  if state.shock and now < state.shock + shockTime then return true end
  for _, entry in ipairs(state.list) do
    if now < entry.start + entry.duration then return true end
  end
  return false
end

function effects.playerPose(state, player, now)
  if not state then return end
  if state.fall then
    local t = math.min((now - state.fall) / 0.8, 1)
    local angle = t * (2 + t) * 2 * math.pi
    local orbit = 0.4 * t * (1 - t)
    return { at = player, width = (1 - t) ^ 2, height = (1 - t) ^ 2, angle = angle,
      dx = math.sin(angle) * orbit, dy = (1 - math.cos(angle)) * orbit / 2 }
  end
  if state.impact and now >= state.impact then
    local height = math.max(0, 1 - (now - state.impact) / impactTime)
    return { at = player, width = 1, height = height, dy = (1 - height) / 2 }
  end
  if state.shock then
    local t = math.min(1, (now - state.shock) / shockTime)
    if t < 0.62 then
      return { at = player, width = 1, height = 1, dx = math.floor(now * 40) % 2 == 0 and 0.05 or -0.05,
        charred = math.floor(now * 16) % 2 == 0 }
    end
    local slump = (t - 0.62) / 0.38 * 0.06
    return { at = player, width = 1, height = 1 - slump, dy = slump / 2, charred = true }
  end
  local portal = state.portal
  if portal and now < portal.start + 0.16 then
    local t = (now - portal.start) / 0.16
    local scale = math.abs(1 - t * 2)
    return { at = t < 0.5 and portal.at or player, width = scale, height = scale, angle = t * 4 * math.pi }
  end
end

function effects.glides(state, now)
  if not state then return end
  for at, glide in pairs(state.glides) do
    local t = (now - glide.start) / glideTime
    if t >= 1 then
      state.glides[at] = nil
    else
      glide.progress = t
    end
  end
  return state.glides
end

local function center(grid, at)
  local x, y = board.cellPosition(grid, at)
  return x + grid.cell / 2, y + grid.cell / 2
end

local function sprite(sheet, grid, name, x, y, size, alpha)
  if size <= 1 then return end
  love.graphics.setColor(1, 1, 1, alpha or 1)
  atlas.draw(sheet, name, grid.landscape, x - size / 2, y - size / 2, size, size)
end

local function circle(mode, x, y, radius, color, alpha)
  theme.color(color, alpha)
  love.graphics.circle(mode, x, y, radius)
end

local function drawAim(sheet, grid, game)
  if game.lost or game.won or game.player < 0 or bit.band(game.powers, rules.SHOVEY_AMMO) == 0 then return end
  local size = grid.cell
  local at = neighbor(game.player, game.direction)
  while at >= 0 and not rules.ShoveyShotStops(game, at) do
    local x, y = center(grid, at)
    if game.objects[at] == 28 then
      circle("line", x, y, size * 0.46, 0xec4030, 230 / 255)
    else
      circle("fill", x, y, size * 0.07, 0xffe296, 190 / 255)
    end
    at = neighbor(at, game.direction)
  end
  local x, y = center(grid, game.player)
  local facing = grid.landscape and (game.direction + 3) % 4 or game.direction
  local dx = facing == 0 and -1 or facing == 2 and 1 or 0
  local dy = facing == 1 and -1 or facing == 3 and 1 or 0
  local held = size * 0.55
  love.graphics.push()
  love.graphics.translate(x + size * (dx * 0.24 + dy * 0.34) - held * (dx * 0.047 - dy * 0.078),
    y + size * (dy * 0.24 - dx * 0.34) - held * (dy * 0.047 + dx * 0.078))
  love.graphics.rotate((facing + 2) % 4 * math.pi / 2)
  sprite(sheet, grid, "projectile", 0, 0, held)
  love.graphics.pop()
end

local function drawShooters(grid, game, now)
  if game.noShooters then return end
  local shooters = game.shooters
  local pulse, size = 0.5 + 0.5 * math.sin(now * 6), grid.cell
  for index = 1, shooters and #shooters or rules.SHOVEY_CELLS do
    local source = shooters and string.byte(shooters, index) or index - 1
    local kind = game.ground[source]
    if rules.ShoveyShooter(kind) then
      local x, y = center(grid, source)
      local phase = rules.ShoveyShooterPhase(game, source)
      local armed = phase == rules.SHOVEY_SHOOTER_INTERVAL - 1
      for pip = 0, rules.SHOVEY_SHOOTER_INTERVAL - 1 do
        local color, alpha = 0x241c20, 175 / 255
        if pip <= phase then
          color, alpha = 0xf5b848, 225 / 255
          if armed then color, alpha = 0xff6e30, 245 / 255 end
        end
        circle("fill", x + (pip - 1) * size * 0.22, y + size * 0.32, size * 0.07, color, alpha)
      end
      if armed and not game.lost and not game.won then
        circle("line", x, y, size * (0.48 + 0.04 * pulse), 0xff5c30, (150 + 95 * pulse) / 255)
        local direction = kind - rules.SHOVEY_SHOOTER_LEFT
        local at = neighbor(source, direction)
        while at >= 0 and not rules.ShoveyEnemyShotStops(game, at) do
          local px, py = center(grid, at)
          circle("fill", px, py, size * (0.06 + 0.02 * pulse), 0xffaa3e, (110 + 75 * pulse) / 255)
          at = neighbor(at, direction)
        end
      end
    end
  end
end

local function bolt(x, y, size, color, alpha)
  local scale = size / 24
  theme.color(color, alpha)
  love.graphics.polygon("fill", x + 13 * scale, y + scale, x + 5 * scale, y + 13 * scale,
    x + 11 * scale, y + 13 * scale, x + 8 * scale, y + 23 * scale,
    x + 19 * scale, y + 9 * scale, x + 13 * scale, y + 9 * scale)
end

local function spark(x, y, size)
  local scale = size / 24
  love.graphics.line(x - 9 * scale, y, x - 4 * scale, y - 4 * scale, x - scale,
    y + 2 * scale, x + 4 * scale, y - 3 * scale, x + 9 * scale, y)
end

local function drawShock(grid, x, y, t, now)
  local size = grid.cell
  if t < 0.18 then
    local fade = 1 - t / 0.18
    bolt(x - size * 0.5, y - size * 2.5, size, 0xfff08c, fade)
    bolt(x - size * 0.5, y - size * 1.5, size, 0xfff08c, fade)
    circle("fill", x, y, size * 0.9, 0xfffad2, 200 / 255 * fade)
  end
  if t < 0.7 then
    local step = math.floor(now * 14) % 1000
    theme.color(0xffec78, 235 / 255)
    for part = 0, 3 do
      local angle = (step * 7 + part * 23) * 0.9
      spark(x + math.cos(angle) * size * 0.42, y + math.sin(angle) * size * 0.42, size * 0.42)
    end
    circle("fill", x, y, size * 0.575, 0xffe678, (math.floor(now * 16) % 2 == 0 and 110 or 50) / 255)
  end
  if t > 0.5 then
    for part = 0, 2 do
      local phase = (now * 0.8 + part / 3) % 1
      local px = x + size * ((part - 1) * 0.14 + 0.06 * math.sin(phase * 2 * math.pi))
      circle("fill", px, y - size * (0.3 + 0.6 * phase), size * (0.18 + 0.22 * phase) / 2,
        0x5a5a60, (1 - phase) * 150 / 255)
    end
  end
end

local function drawImpact(grid, x, y, t)
  local fade, size = 1 - t, grid.cell
  local radius = size * (0.5 + 1.2 * t) / 2
  circle("fill", x, y, radius, 0xff7637, 165 / 255 * fade * fade)
  circle("line", x, y, radius, 0xffe091, 240 / 255 * fade)
  local reach = size * (0.22 + 0.52 * t)
  for part = 0, 5 do
    local angle = part * math.pi / 3
    circle("fill", x + math.cos(angle) * reach, y + math.sin(angle) * reach, size * 0.08 * fade, 0xffcc6c, fade)
  end
end

local function drawStars(sheet, grid, entry, t)
  local x, y = 0, 0
  for _, at in ipairs(entry.cells) do
    local cx, cy = center(grid, at)
    x, y = x + cx, y + cy
  end
  x, y = x / #entry.cells, y / #entry.cells
  local cell = grid.cell
  local glow = cell * (0.7 + t * 1.4) / 2
  local pulse = math.sin(t * math.pi) * (1 - t)
  circle("fill", x, y, glow, 0xffe58d, pulse * 105 / 255)
  circle("line", x, y, glow, 0xfff5c7, pulse * 190 / 255)
  local pull = math.min(1, t / 0.65)
  local eased = pull * pull * (3 - 2 * pull)
  if pull < 1 then
    for _, at in ipairs(entry.cells) do
      local cx, cy = center(grid, at)
      sprite(sheet, grid, "tile-19", cx + (x - cx) * eased, cy + (y - cy) * eased,
        cell * (1 - 0.88 * eased), 1 - pull * pull)
    end
  end
  if t > 0.3 then
    local release = (t - 0.3) / 0.7
    local reach = cell * (0.18 + release * 0.8)
    for part = 0, 7 do
      local angle = (part + 0.5) * math.pi / 4
      local sx, sy = x + math.cos(angle) * reach, y + math.sin(angle) * reach
      local arm = cell * (0.04 + 0.06 * (1 - release))
      theme.color(0xfff2b8, 1 - release)
      love.graphics.polygon("fill", sx, sy - arm, sx + arm * 0.25, sy - arm * 0.25,
        sx + arm, sy, sx + arm * 0.25, sy + arm * 0.25, sx, sy + arm,
        sx - arm * 0.25, sy + arm * 0.25, sx - arm, sy, sx - arm * 0.25, sy - arm * 0.25)
    end
  end
end

local function drawCharge(grid, x, y, t)
  local fade = 1 - t
  local reach = grid.cell * (0.4 + t * 0.55)
  local glow = grid.cell * (1.2 + t * 0.6) / 2
  circle("fill", x, y, glow, 0xfff8b4, 140 / 255 * fade * fade)
  circle("line", x, y, glow, 0x87ebff, 230 / 255 * fade)
  local sparkSize = grid.cell * (0.16 + fade * 0.3)
  theme.color(0xb9f5ff, fade)
  for part = 0, 5 do
    local angle = part * math.pi / 3 + t * 1.2
    local sx, sy = x + math.cos(angle) * reach, y + math.sin(angle) * reach
    spark(sx, sy, sparkSize)
  end
  if t < 0.4 then
    bolt(x - grid.cell * 0.35, y - grid.cell * (0.85 + t * 0.4), grid.cell * 0.7, 0xfff591, 1 - t / 0.4)
  end
end

local function drawEntry(sheet, grid, entry, t)
  local x, y = center(grid, entry.at)
  local cell, kind = grid.cell, entry.kind
  if kind == "pit" then
    circle("line", x, y, cell * (0.5 + 0.55 * t) / 2, entry.color, (1 - t) * 210 / 255)
    sprite(sheet, grid, entry.sprite, x, y + t * cell * 0.08, cell * 0.85 * (1 - t))
  elseif kind == "blast" or kind == "burst" then
    local name = kind == "blast" and "explosion-" .. math.min(7, math.floor(t * 8)) or
      "burst-" .. math.min(5, math.floor(t * 6))
    sprite(sheet, grid, name, x, y, cell * (kind == "blast" and 2.4 or 1.4))
  elseif kind == "shot" or kind == "enemy" then
    local tx, ty = center(grid, entry.to)
    local px, py = x + (tx - x) * t, y + (ty - y) * t
    if kind == "shot" then
      sprite(sheet, grid, "projectile", px, py, cell * 0.45)
    else
      if t < 0.42 then circle("fill", x, y, cell * 0.36, 0xffc05d, (1 - t / 0.42) * 235 / 255) end
      if entry.cells > 0 then
        local tail = math.max(0, t - 0.65 / entry.cells)
        local sx, sy = x + (tx - x) * tail, y + (ty - y) * tail
        local radius = cell * 0.065
        theme.color(0xff5c2a, (1 - t) * 170 / 255)
        love.graphics.rectangle("fill", math.min(sx, px) - radius, math.min(sy, py) - radius,
          math.abs(sx - px) + radius * 2, math.abs(sy - py) + radius * 2, radius)
        circle("fill", px, py, cell * 0.17, 0xff762a, (1 - t) * 235 / 255)
        circle("fill", px, py, cell * 0.085, 0xfff4b0, 1 - t)
      end
    end
  elseif kind == "stars" then
    drawStars(sheet, grid, entry, t)
  elseif kind == "charge" then
    drawCharge(grid, x, y, t)
  end
end

function effects.draw(sheet, grid, state, game, now)
  drawShooters(grid, game, now)
  drawAim(sheet, grid, game)
  if not state then return end
  if state.shock then
    local x, y = center(grid, game.player)
    drawShock(grid, x, y, math.min(1, (now - state.shock) / shockTime), now)
  elseif state.impact and now >= state.impact and now < state.impact + impactTime then
    local x, y = center(grid, game.player)
    drawImpact(grid, x, y, (now - state.impact) / impactTime)
  end
  for index = #state.list, 1, -1 do
    local entry = state.list[index]
    if now >= entry.start + entry.duration then table.remove(state.list, index) end
  end
  for _, entry in ipairs(state.list) do
    if now >= entry.start and (entry.kind ~= "charge" or not game.lost) then
      drawEntry(sheet, grid, entry, (now - entry.start) / entry.duration)
    end
  end
end

return effects
