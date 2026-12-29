local atlas = {}
local directory = "assets/shovey/sprites/"

-- atlas.frames is written by scripts/sprite_frames.py: a header, one line for
-- each page, then a sorted line of equal length for each sprite.
local NAME, LINE = 30, 53

local function loadPage(source)
  if not source.image then
    source.image = love.graphics.newImage(directory .. source.file)
    source.image:setFilter("nearest", "nearest")
  end
  return source
end

function atlas.load()
  local text = assert(love.filesystem.read(directory .. "atlas.frames"))
  local at = 1
  local function line()
    local stop = assert(string.find(text, "\n", at, true), "the sprite file ends early")
    local found = string.sub(text, at, stop - 1)
    at = stop + 1
    return found
  end
  local count = tonumber(string.match(line(), "^SPRITES 1 (%d)$"))
  assert(count, "expected a Shovey sprite file")
  local pages = {}
  for number = 1, count do
    local image, width, height = string.match(line(), "^(%S+) (%d+) (%d+)$")
    local source = {
      file = image,
      width = tonumber(width), height = tonumber(height),
    }
    -- Keep the common sheet ready for the first tap. Login skins and moss
    -- overlays share one texture each, loaded on the first matching frame.
    if number == 1 then loadPage(source) end
    pages[number] = source
  end
  -- A sprite is read when first asked for, which also records its source.
  local sources = {}
  local frames = setmetatable({}, { __index = function(found, key)
    local name = key .. string.rep(" ", NAME - #key)
    local low, high = 0, math.floor((#text - at + 1) / LINE) - 1
    while low <= high do
      local middle = math.floor((low + high) / 2)
      local start = at + middle * LINE
      local here = string.sub(text, start, start + NAME - 1)
      if here == name then
        local page, x, y, width, height =
          string.match(string.sub(text, start + NAME, start + LINE - 2), "^ (%d) (%d+) (%d+) (%d+) (%d+)$")
        local frame = { tonumber(x), tonumber(y), tonumber(width), tonumber(height) }
        found[key], sources[key] = frame, loadPage(pages[tonumber(page)])
        return frame
      elseif here < name then
        low = middle + 1
      else
        high = middle - 1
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
