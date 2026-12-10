-- The engine always uses the original 12 by 20 board and zero-based cells.
local orientation = { BOARD_WIDTH = 12, BOARD_HEIGHT = 20, BOARD_CELLS = 240 }

function orientation.BoardLandscape(width, height)
  return width > height
end

function orientation.BoardDisplayIndex(at, landscape)
  if at < 0 or at >= orientation.BOARD_CELLS then
    return -1
  end
  if not landscape then
    return at
  end
  local x = at % orientation.BOARD_WIDTH
  local y = math.floor(at / orientation.BOARD_WIDTH)
  return (orientation.BOARD_WIDTH - 1 - x) * orientation.BOARD_HEIGHT + y
end

function orientation.BoardLogicalIndex(at, landscape)
  if at < 0 or at >= orientation.BOARD_CELLS then
    return -1
  end
  if not landscape then
    return at
  end
  local x = at % orientation.BOARD_HEIGHT
  local y = math.floor(at / orientation.BOARD_HEIGHT)
  return orientation.BOARD_WIDTH - 1 - y + x * orientation.BOARD_WIDTH
end

function orientation.BoardEngineDirection(visible, landscape)
  if visible < 0 or visible > 3 then
    return -1
  end
  return landscape and (visible + 1) % 4 or visible
end

return orientation
