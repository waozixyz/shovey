local client = require("../entity/profile/client.ts")
local theme = require("./shovey_theme")

local profile = {}
local refreshAt = 0
local images = {}
local image, quad, portrait

function profile.refresh()
  refreshAt = 0
end

function profile.update(now)
  if now < refreshAt then return end
  refreshAt = now + 2
  local picture = client.entityPicture("shovey")
  if not picture then
    portrait = nil
    return
  end
  if portrait and portrait.image == picture.image and portrait.x == picture.x and
      portrait.y == picture.y and portrait.width == picture.width and portrait.height == picture.height then
    return
  end
  portrait = picture
  image = images[picture.image]
  if not image then
    image = love.graphics.newImage(picture.image)
    image:setFilter("linear", "linear")
    images[picture.image] = image
  end
  quad = love.graphics.newQuad(picture.x, picture.y, picture.width, picture.height,
    image:getWidth(), image:getHeight())
end

function profile.draw(view, x, y)
  if not portrait then return end
  local size = 44
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(image, quad, x, y, 0, size / portrait.width, size / portrait.height)
  theme.hit(view, x, y, size, size, function()
    client.openEntityProfile("shovey")
    profile.refresh()
  end, size / 2, "entity-profile")
end

return profile
