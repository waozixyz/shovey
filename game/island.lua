-- Shovey Island is the paid expansion, and its source stays private. A build
-- made with the private Island folder carries it; any other build has none,
-- and the title then shows no Island cover.
local found, island = pcall(function() return require("../src/island/lua/island") end)
return found and island or nil
