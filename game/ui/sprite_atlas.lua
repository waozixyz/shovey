local json = require("../puzzle/json")
local atlas = {}
local directory = "assets/shovey/sprites/"

function atlas.load()
  local description = json.decode(assert(love.filesystem.read(directory .. "atlas.json")))
  local pages = {}
  local function load(page)
    local source = {
      image = love.graphics.newImage(directory .. page.image),
      width = page.size[1], height = page.size[2],
    }
    source.image:setFilter("nearest", "nearest")
    pages[#pages + 1] = { frames = page.frames, source = source }
  end
  load(description)
  for _, page in ipairs(description.pages or {}) do load(page) end
  -- A sprite is found on its page when first asked for, which also records its
  -- source. tests/sprite_atlas_test.py checks that no name is on two pages.
  local sources = {}
  local frames = setmetatable({}, { __index = function(found, key)
    for index = 1, #pages do
      local frame = pages[index].frames[key]
      if frame then
        found[key], sources[key] = frame, pages[index].source
        return frame
      end
    end
  end })
  return { frames = frames, sources = sources, portrait = {}, landscape = {} }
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
