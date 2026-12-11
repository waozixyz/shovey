local process = require("ziran/process")
local solver = require("./tools/solver/native")
local adapter = require("./tools/solver/classic_api")

process.exit(solver.run(adapter, process.argv()))
