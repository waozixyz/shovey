local change = { HOLD = 750, FADE_IN = 350, FULL = 1000 }
local fadeOut = 300

function change.elapsed(now, started)
  if started == nil then return -1 end
  return math.min(60000, math.max(0, math.floor((now - started) * 1000)))
end

function change.continues(ms)
  return ms >= change.HOLD
end

function change.shade(win, entered)
  if win >= 0 then
    local fading = math.max(0, math.min(fadeOut, win - (change.HOLD - fadeOut)))
    return math.floor(fading * change.FULL / fadeOut)
  end
  if entered >= 0 and entered < change.FADE_IN then
    return change.FULL - math.floor(entered * change.FULL / change.FADE_IN)
  end
  return 0
end

return change
