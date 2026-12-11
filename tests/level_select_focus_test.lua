local focus = require("../game/map/level_select").focus

assert(focus(0, 74, 98) == 74, "first opening follows earned progress")
assert(focus(9, 98, 98) == 9, "replaying an older level focuses that level")
assert(focus(10, 74, 98) == 10, "advancing changes focus")
assert(focus(0, 0, 98) == 1, "the selector starts on the first level")
assert(focus(0, 120, 98) == 98, "earned progress is clamped to the list")
assert(focus(120, 74, 98) == 74, "a missing played level falls back to earned progress")
print("Level selector focus: earned default, replayed level, advanced level and bounds passed")
