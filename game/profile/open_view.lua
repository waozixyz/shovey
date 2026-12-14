-- Entity measures its controls while constructing the profile. Open the ZX
-- surface first, then keep one view (and its state) across layout passes.
return function(ui, entity, options, fontPath)
  local view
  ui.open(function()
    if not view then
      view = entity.profileView(options)
      if not view then error("Entity cannot show its profile in " .. options.language) end
    end
    return view
  end, fontPath)
end
