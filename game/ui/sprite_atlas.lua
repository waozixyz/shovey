local json = require("../puzzle/json")
local atlas = {}
local directory = "assets/shovey/sprites/"

function atlas.load()
  local description = json.decode(assert(love.filesystem.read(directory .. "atlas.json")))
  local sheet = { frames = {}, sources = {}, portrait = {}, landscape = {} }
  local function load(page)
    local source = {
      image = love.graphics.newImage(directory .. page.image),
      width = page.size[1], height = page.size[2],
    }
    source.image:setFilter("nearest", "nearest")
    for key, frame in pairs(page.frames) do
      assert(not sheet.frames[key], "Duplicate Shovey sprite " .. key)
      sheet.frames[key] = frame
      sheet.sources[key] = source
    end
  end
  load(description)
  for _, page in ipairs(description.pages or {}) do load(page) end
  return sheet
end

function atlas.sprite(sheet, name, landscape)
  local quads = landscape and sheet.landscape or sheet.portrait
  local sprite = quads[name]
  if not sprite then
    local key = (landscape and "landscape/" or "portrait/") .. name
    local frame = assert(sheet.frames[key], "Unknown Shovey sprite " .. key)
    local source = sheet.sources[key]
    sprite = {
      image = source.image,
      quad = love.graphics.newQuad(frame[1], frame[2], frame[3], frame[4], source.width, source.height),
      width = frame[3], height = frame[4],
    }
    quads[name] = sprite
  end
  return sprite
end

function atlas.draw(sheet, name, landscape, x, y, width, height)
  local sprite = atlas.sprite(sheet, name, landscape)
  love.graphics.draw(sprite.image, sprite.quad, x, y, 0, width / sprite.width, height / sprite.height)
end

return atlas
