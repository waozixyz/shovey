local data = require("../levels/authoring")
local atlas = require("../../game/ui/sprite_atlas")
local board = require("../../game/play/shovey_board")
local art = {}

function art.setup(title, width, height, draw)
  local sheet, frames = nil, 0
  local display = os.getenv("DISPLAY")
  local capture = display and os.getenv("SHOVEY_ART_PRIVATE_DISPLAY") == display
  local window = "window=$(xdotool search --onlyvisible --name " .. data.quote("^" .. title .. "$") .. ") && "
  function love.load()
    love.window.setTitle(title)
    love.window.setMode(width, height, { resizable = false })
    love.filesystem.mountFullPath(love.filesystem.getWorkingDirectory(), "")
    sheet = atlas.load()
  end
  function love.draw()
    love.graphics.clear(236 / 255, 241 / 255, 238 / 255, 1)
    draw(sheet)
    frames = frames + 1
  end
  function love.update()
    -- Reposition the resized window before presenting the captured frame.
    if capture and frames == 2 then
      assert(data.exec(window .. 'xdotool windowmove "$window" 0 0'), "cannot position the capture window")
    elseif capture and frames == 4 then
      local path = assert(os.getenv("SHOVEY_ART_OUTPUT"), "capture output path is missing")
      assert(data.exec(window .. 'import -window "$window" ' .. data.quote("png:" .. path)), "PNG capture failed")
      love.event.quit()
    end
  end
end

function art.board(sheet, game, x, y, width, height, landscape)
  local grid = board.layout(x, y, width, height, landscape, true)
  board.draw(sheet, game, grid, board.layers(game, 0, landscape), nil, true, 0)
  return grid
end

return art
