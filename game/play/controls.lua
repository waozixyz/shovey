local orientation = require("../ui/orientation")
local board = require("./shovey_board")
local controls = { REPEAT_SECONDS = 0.16 }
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
  if gesture.swiped then return -1 end
  local visible = controls.TouchDirection(x - gesture.x, y - gesture.y, grid.cell * 0.6)
  if visible < 0 then return -1 end
  gesture.swiped = true
  return orientation.BoardEngineDirection(visible, grid.landscape)
end

function controls.release(gesture, grid, player, x, y)
  if gesture.swiped then return -1, false end
  -- A quick swipe may cross the threshold only in the release event.
  local direction = controls.drag(gesture, grid, x, y)
  if direction >= 0 then return direction, false end
  return controls.tap(grid, player, x, y)
end

return controls
