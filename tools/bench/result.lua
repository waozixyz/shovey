-- Compare the same Level 1 result with and without the board canvas.
local result = require("../../game/play/result_view")
local locales = require("../../game/i18n/locales")
return function()
  assert(locales.select("en"))
  local regions = os.getenv("SHOVEY_RESULT_REGIONS") == "1"
  local w, h = 390, 844
  if regions then w, h = 480, 820 end
  local target = love.graphics.newCanvas(w, h)
  local frame = { width = w, height = h, dpi = target:getDPIScale(), image = love.graphics.newCanvas(w, h) }
  frame.image:setFilter("nearest", "nearest")
  local game = { level = 1 }
  local view = { width = w, height = h, game = game, now = 1, resultAt = 0, resultGame = game,
    score = function() return 1000, 3 end }
  local function draw()
    view.targets = {}
    love.graphics.clear(245 / 255, 236 / 255, 217 / 255, 1)
    result.draw(view)
    assert(#view.targets == 2)
  end
  if regions then view.reward = require("../../game/shop/completion_coins").AMOUNT end
  local animated = not regions and os.getenv("SHOVEY_RESULT_ANIMATION") == "1"
  local function sample(cache, count)
    view.boardFrame = cache
    if animated then frame.result = nil end
    local start = love.timer.getTime()
    for i = 1, count do
      if animated then view.now = (i - 1) / 30 end
      target:renderTo(draw)
    end
    local pixels = target:newImageData()
    return (love.timer.getTime() - start) * 1000, pixels
  end
  local warmup = animated and 12 or 1
  local _, direct = sample(nil, warmup)
  local _, retained = sample(frame, warmup)
  assert(direct:getString() == retained:getString())
  if regions then
    -- Only change the submitted area. Both samples reuse the same pixels,
    -- card, hit targets and target clear. Switch outside the timed loop.
    local saved = frame.result
    local panel = assert(saved.panel)
    local function copy(crop, count)
      saved.panel = crop and panel or nil
      return sample(frame, count)
    end
    local _, full = copy(false, 1)
    assert(full:getString() == retained:getString())
    for pair = 1, 5 do
      local a, b
      if pair % 2 == 1 then a = copy(false, 12); b = copy(true, 12)
      else b = copy(true, 12); a = copy(false, 12) end
      print("12 settled reward frames ms full / regions", a, b)
    end
    return
  end
  for pair = 1, 5 do
    local a, b
    if pair % 2 == 1 then a = sample(nil, 12); b = sample(frame, 12)
    else b = sample(frame, 12); a = sample(nil, 12) end
    print(animated and "12 animated result frames ms direct / retained" or "12 settled result frames ms direct / retained", a, b)
  end
end
