local orientation = require("../ui/orientation")
local board = require("./shovey_board")
local controls = { REPEAT_SECONDS = 0.16 }
local HOLD_SECONDS = 0.30
local keyboard = { left = 0, a = 0, up = 1, w = 1, right = 2, d = 2, down = 3, s = 3 }

function controls.GameKeyDirection(key, landscape)
  return orientation.BoardEngineDirection(keyboard[key] or -1, landscape)
end

function controls.TouchDirection(dx, dy, distance)
  if math.abs(dx) < distance and math.abs(dy) < distance then
    return -1
  end
  if math.abs(dx) > math.abs(dy) then
    return dx < 0 and 0 or 2
  end
  return dy < 0 and 1 or 3
end

function controls.tap(grid, player, x, y)
  local cell = board.cellAt(grid, x, y)
  if cell == player then
    return -1, true
  end
  if cell >= 0 then
    local width = orientation.BOARD_WIDTH
    return controls.TouchDirection(cell % width - player % width,
      math.floor(cell / width) - math.floor(player / width), 1), false
  end
  local left, top = board.cellPosition(grid, player)
  local radius = grid.cell / 2
  local visible = controls.TouchDirection(x - left - radius, y - top - radius, radius)
  return orientation.BoardEngineDirection(visible, grid.landscape), false
end

function controls.drag(gesture, grid, x, y)
  local dx, dy = x - gesture.x, y - gesture.y
  if gesture.held then
    -- Movement along the held direction keeps the finger's latest position,
    -- so a swipe another way turns after the same distance as a first swipe.
    local direction = orientation.BoardEngineDirection(controls.TouchDirection(dx, dy, 0), grid.landscape)
    if direction == gesture.direction then
      gesture.x, gesture.y = x, y
      return -1
    end
    if controls.TouchDirection(dx, dy, grid.cell * 0.6) < 0 then return -1 end
    gesture.x, gesture.y, gesture.nextStep, gesture.direction = x, y, nil, direction
    return direction
  end
  if gesture.direction then
    -- A continuing swipe is still one move. Start timing the hold once it
    -- settles, tolerating small movements from a resting finger.
    if math.max(math.abs(dx), math.abs(dy)) >= grid.cell * 0.15 then
      gesture.x, gesture.y, gesture.nextStep = x, y, nil
    end
    return -1
  end
  local visible = controls.TouchDirection(dx, dy, grid.cell * 0.6)
  if visible < 0 then return -1 end
  gesture.x, gesture.y, gesture.nextStep = x, y, nil
  gesture.direction = orientation.BoardEngineDirection(visible, grid.landscape)
  return gesture.direction
end

function controls.hold(gesture, grid, player, now)
  -- Arm on the first update so a slow frame before the press cannot count
  -- as time held. Schedule from now to avoid replaying missed steps.
  if not gesture.nextStep then
    gesture.nextStep = now + (gesture.held and controls.REPEAT_SECONDS or HOLD_SECONDS)
  end
  if now < gesture.nextStep then return -1 end
  gesture.nextStep = now + controls.REPEAT_SECONDS
  if not gesture.direction then
    local direction = controls.tap(grid, player, gesture.x, gesture.y)
    if direction < 0 then return -1 end
    gesture.direction = direction
  end
  gesture.held = true
  return gesture.direction
end

function controls.release(gesture, grid, player, x, y)
  if gesture.direction then return -1, false end
  -- A quick swipe may cross the threshold only in the release event.
  local direction = controls.drag(gesture, grid, x, y)
  if direction >= 0 then return direction, false end
  return controls.tap(grid, player, x, y)
end

return controls
