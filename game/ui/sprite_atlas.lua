local json = require("../puzzle/json")
local atlas = {}
local directory = "assets/shovey/sprites/"

function atlas.load()
  local description = json.decode(assert(love.filesystem.read(directory .. "atlas.json")))
  local image = love.graphics.newImage(directory .. description.image)
  image:setFilter("nearest", "nearest")
  return {
    image = image, width = description.size[1], height = description.size[2],
    frames = description.frames, quads = {},
  }
end

function atlas.draw(sheet, name, landscape, x, y, width, height)
  local key = (landscape and "landscape/" or "portrait/") .. name
  local sprite = sheet.quads[key]
  if not sprite then
    local frame = assert(sheet.frames[key], "Unknown Shovey sprite " .. key)
    sprite = {
      quad = love.graphics.newQuad(frame[1], frame[2], frame[3], frame[4], sheet.width, sheet.height),
      width = frame[3], height = frame[4],
    }
    sheet.quads[key] = sprite
  end
  love.graphics.draw(sheet.image, sprite.quad, x, y, 0, width / sprite.width, height / sprite.height)
end

return atlas
