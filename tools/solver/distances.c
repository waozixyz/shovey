/* Search priorities for Shovey's fixed board. All floor permissions still
   come from the production rules; these fields never reject a real move. */
#include "zx/runtime.h"
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

enum { CELLS = 240, FAR = 1000 };

enum { PIT, BALL, COLOR_GOAL, COLOR_BLOCK, HOME, CRATE, PAINT, LEVER, CLASS_COUNT };

typedef struct {
  int classes[CLASS_COUNT][256], ball_kinds[6];
  bool positional[256], optimistic[256], dynamic_floor[256];
  bool floor_permissions[256][256];
} Classifications;

static const ZxClass classifications_class = {"Shovey priority classifications", free,
                                              NULL};

typedef struct {
  ZxRuntime *runtime;
  ZxValue callbacks, game;
  const Classifications *classifications;
  int ground[CELLS], objects[CELLS];
  int piece;
  bool dynamic, spare;
  ZxValue shut, bridges;
  signed char allowed[2][CELLS], lasting[2][256], positional[256];
  signed char actual[CELLS], actual_kind[256];
} Field;

enum {
  DISTANCE_GROUND,
  DISTANCE_OBJECTS,
  DISTANCE_PLAYER,
  DISTANCE_POWERS,
  DISTANCE_DOORS,
  DISTANCE_SPARE,
  DISTANCE_PLATE,
  DISTANCE_BALL,
  DISTANCE_GOALDONE,
  DISTANCE_AREAS,
  DISTANCE_SWITCH,
  DISTANCE_OPEN,
  DISTANCE_SHUT,
  DISTANCE_SHOTSTOPS,
  DISTANCE_REMAINING,
  DISTANCE_KEY_COUNT
};

static const char *const distance_names[DISTANCE_KEY_COUNT] = {
    "ground",   "objects", "player", "powers", "doors", "spare",     "plate",    "ball",
    "goalDone", "areas",   "switch", "open",   "shut",  "shotStops", "remaining"};

static ZxValue cached_property(ZxValue fn, ZxValue table, int key) {
  return zx_table_get(table, fn.heap->items[6].heap->items[key]);
}

static int neighbor(int at, int side) {
  if (at < 0 || at >= CELLS) {
    return -1;
  }
  if (side == 0 && at % 12 > 0) {
    return at - 1;
  }
  if (side == 1 && at >= 12) {
    return at - 12;
  }
  if (side == 2 && at % 12 < 11) {
    return at + 1;
  }
  if (side == 3 && at < 228) {
    return at + 12;
  }
  return -1;
}

static int cell(ZxValue layer, int at) {
  if (at > 0 && layer.type == ZX_TABLE && (size_t)at <= layer.heap->length) {
    return (int)layer.heap->items[at - 1].number;
  }
  return (int)zx_table_get(layer, zx_number(at)).number;
}

static bool allows(Field *field, int at, int walker) {
  if (at < 0) {
    return false;
  }
  if (field->allowed[walker][at]) {
    return field->allowed[walker][at] > 0;
  }
  signed char *cached;
  ZxValue args[4], callback;
  size_t count;
  int piece = walker ? 10 : field->piece;
  if (field->dynamic) {
    int kind = field->ground[at];
    if (!field->positional[kind]) {
      field->positional[kind] = field->classifications->positional[kind] ? 1 : -1;
    }
    bool positional = field->positional[kind] > 0;
    cached = positional ? &field->allowed[walker][at] : &field->lasting[walker][kind];
    if (field->spare && field->classifications->optimistic[kind]) {
      *cached = field->allowed[walker][at] = 1;
      return true;
    }
    if (!field->classifications->dynamic_floor[kind]) {
      *cached = field->classifications->floor_permissions[kind][piece] ? 1 : -1;
      field->allowed[walker][at] = *cached;
      return *cached > 0;
    }
    callback = field->callbacks.heap->items[0];
    args[0] = field->game;
    args[1] = zx_number(at);
    args[2] = zx_number(piece);
    count = 3;
  } else {
    int kind = field->ground[at];
    cached = &field->lasting[walker][kind];
    callback = field->callbacks.heap->items[2];
    args[0] = zx_number(kind);
    args[1] = zx_number(piece);
    args[2] = field->shut;
    args[3] = field->bridges;
    count = 4;
  }
  if (!*cached) {
    bool passable = zx_truth(zx_call(field->runtime, callback, args, count));
    if (!field->dynamic) {
      passable = !passable;
    }
    *cached = passable ? 1 : -1;
  }
  field->allowed[walker][at] = *cached;
  return *cached > 0;
}

static Field field_for(ZxRuntime *r, ZxValue fn, ZxValue game) {
  Field field;
  memset(&field, 0, sizeof field);
  field.runtime = r;
  field.callbacks = fn;
  field.game = game;
  field.classifications = zx_userdata_data(fn.heap->items[5], &classifications_class);
  ZxValue ground = cached_property(fn, game, DISTANCE_GROUND);
  ZxValue objects = cached_property(fn, game, DISTANCE_OBJECTS);
  for (int at = 0; at < CELLS; at++) {
    field.ground[at] = cell(ground, at);
    field.objects[at] = cell(objects, at);
  }
  return field;
}

static void push_costs(Field *field, const int *sources, const int *starts,
                       int source_count, int costs[CELLS]) {
  int queue[CELLS], head = 0, used = 0;
  bool queued[CELLS] = {false};
  for (int at = 0; at < CELLS; at++) {
    costs[at] = FAR;
  }
  for (int index = 0; index < source_count; index++) {
    int at = sources[index];
    int start = starts ? starts[index] : 0;
    if (start < costs[at]) {
      costs[at] = start;
    }
    if (!queued[at]) {
      queue[(head + used++) % CELLS] = at;
      queued[at] = true;
    }
  }
  while (used) {
    int at = queue[head];
    head = (head + 1) % CELLS;
    used--;
    queued[at] = false;
    for (int side = 0; side < 4; side++) {
      int from = neighbor(at, side), behind = neighbor(from, side);
      if (behind < 0 || !allows(field, from, 0) || !allows(field, behind, 1)) {
        continue;
      }
      int cost = costs[at] + 1;
      if (field->dynamic) {
        int object = field->objects[from];
        if (object && object != field->piece) {
          cost += 3;
        }
        if (field->objects[behind]) {
          cost += 3;
        }
      }
      if (cost >= costs[from]) {
        continue;
      }
      costs[from] = cost;
      if (!queued[from]) {
        queue[(head + used++) % CELLS] = from;
        queued[from] = true;
      }
    }
  }
}

static ZxValue push_field(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if ((count != 6 && count != 7) || args[0].type != ZX_TABLE ||
      args[2].type != ZX_TABLE) {
    zx_error("Shovey push field requires a board and destinations");
  }
  Field field = field_for(r, fn, args[0]);
  field.piece = (int)args[1].number;
  field.dynamic = args[3].type == ZX_TABLE;
  field.shut = args[4];
  field.bridges = args[5];
  field.spare = count == 7 && zx_truth(args[6]);
  int costs[CELLS], sources[CELLS], starts[CELLS];
  size_t source_count = zx_table_length(args[2]);
  if (source_count > CELLS) {
    zx_error("too many Shovey destinations");
  }
  for (size_t index = 0; index < source_count; index++) {
    sources[index] = cell(args[2], (int)index + 1);
    if (sources[index] < 0 || sources[index] >= CELLS) {
      zx_error("invalid Shovey destination");
    }
    starts[index] = field.dynamic ? cell(args[3], (int)index + 1) : 0;
  }
  push_costs(&field, sources, field.dynamic ? starts : NULL, (int)source_count, costs);
  ZxValue result = zx_table(r, 239, 2);
  ZxRoots roots = {r->roots, &result, 1};
  r->roots = &roots;
  for (int at = 0; at < CELLS; at++) {
    if (costs[at] < FAR) {
      zx_table_set(r, result, zx_number(at), zx_number(costs[at]));
    }
  }
  r->roots = roots.parent;
  return result;
}

static void walk_costs(Field *field, int player, int blockage, int costs[CELLS],
                       int previous[CELLS]) {
  int queue[CELLS], head = 0, used = 1;
  bool queued[CELLS] = {false};
  for (int at = 0; at < CELLS; at++) {
    costs[at] = FAR;
    previous[at] = -1;
  }
  costs[player] = 0;
  queue[0] = player;
  queued[player] = true;
  while (used) {
    int at = queue[head];
    head = (head + 1) % CELLS;
    used--;
    queued[at] = false;
    for (int side = 0; side < 4; side++) {
      int to = neighbor(at, side);
      if (!allows(field, to, 1)) {
        continue;
      }
      int cost = costs[at] + 1, object = field->objects[to];
      if (object && object != 40) {
        cost += blockage;
      }
      /* The optimistic permission above and the actual floor permission
         have different costs, so keep their caches separate. */
      if (!field->actual[to]) {
        int kind = field->ground[to];
        signed char *cached = field->positional[kind] > 0 ? &field->actual[to]
                                                          : &field->actual_kind[kind];
        if (!*cached) {
          if (!field->classifications->dynamic_floor[kind]) {
            *cached = field->classifications->floor_permissions[kind][10] ? 1 : -1;
          } else {
            ZxValue permission_args[] = {field->game, zx_number(to), zx_number(10)};
            *cached = zx_truth(zx_call(field->runtime, field->callbacks.heap->items[0],
                                       permission_args, 3))
                          ? 1
                          : -1;
          }
        }
        field->actual[to] = *cached;
      }
      if (field->actual[to] < 0) {
        cost += blockage;
      }
      if (cost >= costs[to]) {
        continue;
      }
      costs[to] = cost;
      previous[to] = at;
      if (!queued[to]) {
        queue[(head + used++) % CELLS] = to;
        queued[to] = true;
      }
    }
  }
}

static ZxValue walk_field(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 2 || args[0].type != ZX_TABLE) {
    zx_error("Shovey walk field requires a board");
  }
  Field field = field_for(r, fn, args[0]);
  field.dynamic = true;
  field.spare = true;
  int player = (int)cached_property(fn, args[0], DISTANCE_PLAYER).number;
  int costs[CELLS], previous[CELLS];
  walk_costs(&field, player, (int)args[1].number, costs, previous);
  ZxValue values[3] = {zx_void(), zx_void(), zx_void()};
  ZxRoots roots = {r->roots, values, 3};
  r->roots = &roots;
  for (int i = 0; i < 3; i++) {
    values[i] = zx_table(r, 239, 2);
  }
  for (int at = 0; at < CELLS; at++) {
    if (costs[at] < FAR) {
      zx_table_set(r, values[1], zx_number(at), zx_number(costs[at]));
    }
    if (previous[at] >= 0) {
      zx_table_set(r, values[2], zx_number(at), zx_number(previous[at]));
    }
  }
  zx_table_set(r, values[0], zx_number(1), values[1]);
  zx_table_set(r, values[0], zx_number(2), values[2]);
  r->roots = roots.parent;
  return values[0];
}

/* The CLI evaluates the same priorities as classic_estimate.lua in C.
   Kind classifications and the exceptional rules remain production callbacks. */
enum { GOAL_COST = 32, LIST_CAPACITY = CELLS * 8 };

typedef struct {
  int values[LIST_CAPACITY], count;
} CellList;

static const char *const class_names[CLASS_COUNT] = {
    "pit", "ball", "colorGoal", "colorBlock", "home", "crate", "paint", "lever"};

static void append(CellList *list, int at) {
  if (list->count == LIST_CAPACITY) {
    zx_error("too many Shovey priority destinations");
  }
  list->values[list->count++] = at;
}

static int taxicab(int first, int second) {
  return abs(first % 12 - second % 12) + abs(first / 12 - second / 12);
}

static int nearest_cell(int from, const CellList *list) {
  int best = FAR;
  for (int i = 0; i < list->count; i++) {
    int to = list->values[i], steps = taxicab(from, to);
    if (to != from && steps < best) {
      best = steps;
    }
  }
  return best < FAR ? best : 0;
}

static int distance_at(ZxValue table, int at) {
  ZxValue value = zx_table_get(table, zx_number(at));
  return value.type == ZX_NUMBER ? (int)value.number : FAR;
}

static int area_at(ZxValue areas, int at) {
  ZxValue value = zx_table_get(areas, zx_number(at));
  return value.type == ZX_NUMBER ? (int)value.number : -1;
}

static bool goal_done(ZxRuntime *r, ZxValue callback, int ground, int object) {
  ZxValue args[] = {zx_number(ground), zx_number(object)};
  return zx_truth(zx_call(r, callback, args, 2));
}

static ZxValue score(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 2 || args[0].type != ZX_TABLE || args[1].type != ZX_TABLE) {
    zx_error("Shovey priorities require a board and prepared terrain");
  }
  ZxValue game = args[0], terrain = args[1], config = fn.heap->items[4];
  const Classifications *classifications =
      zx_userdata_data(fn.heap->items[5], &classifications_class);
  const int(*classes)[256] = classifications->classes;
  ZxValue done = cached_property(fn, config, DISTANCE_GOALDONE);
  ZxValue ground = cached_property(fn, game, DISTANCE_GROUND);
  ZxValue objects = cached_property(fn, game, DISTANCE_OBJECTS);
  ZxValue plate_fields = cached_property(fn, terrain, DISTANCE_PLATE);
  ZxValue ball_fields = cached_property(fn, terrain, DISTANCE_BALL);
  int player = (int)cached_property(fn, game, DISTANCE_PLAYER).number;
  int powers = (int)cached_property(fn, game, DISTANCE_POWERS).number;
  bool doors = zx_truth(cached_property(fn, terrain, DISTANCE_DOORS));
  bool spare = zx_truth(cached_property(fn, terrain, DISTANCE_SPARE)), shut = doors;
  CellList balls[6], holes[6];
  CellList crates, plates, painters, goals, homes;
  CellList rings, rests, stars, targets, ammunition, door_pieces;
  for (int color = 0; color < 6; color++) {
    balls[color].count = holes[color].count = 0;
  }
  crates.count = plates.count = painters.count = goals.count = homes.count = 0;
  rings.count = rests.count = stars.count = targets.count = ammunition.count =
      door_pieces.count = 0;
  int total = 0, ball_count = 0;
  for (int at = 0; at < CELLS; at++) {
    int floor = cell(ground, at), object = cell(objects, at);
    if (!floor && !object) {
      continue;
    }
    int ball = classes[BALL][object], pit = classes[PIT][floor];
    bool crate = classes[CRATE][object] != 0;
    bool color_goal = classes[COLOR_GOAL][floor] != 0;
    if (ball > 0) {
      append(&balls[ball - 1], at);
      ball_count++;
    }
    if (pit > 0) {
      append(&holes[pit - 1], at);
    }
    if (classes[PAINT][floor] > 0) {
      append(&painters, at);
    }
    if (crate && floor != 18) {
      append(&crates, at);
    }
    if (!crate && floor == 18 && zx_truth(zx_table_get(plate_fields, zx_number(at)))) {
      append(&plates, at);
    }
    if (classes[COLOR_BLOCK][object] != 0 && !color_goal) {
      append(&rings, at);
    }
    if (color_goal && !goal_done(r, done, floor, object)) {
      append(&rests, at);
    }
    if (classes[HOME][floor] != 0) {
      append(&homes, at);
    }
    if (object == 19) {
      append(&stars, at);
    }
    if (object == 28) {
      append(&targets, at);
    }
    if (floor == 26 && !(powers & 8)) {
      append(&ammunition, at);
    }
    if (floor == 13 && object) {
      shut = false;
    }
    if (floor == 21 || floor == 56 || object == 40) {
      append(&goals, at);
      total += GOAL_COST;
    }
    if (object == 40) {
      total += taxicab(at, player);
    }
    if (floor == 29 || floor == 30) {
      total++;
    }
  }
  if (ball_count) {
    total += plates.count * 16;
  }

  for (int color = 0; color < 6; color++) {
    if (!balls[color].count) {
      continue;
    }
    int sources[CELLS], starts[CELLS], costs[CELLS], source_count = 0;
    for (int i = 0; i < holes[color].count; i++) {
      sources[source_count] = holes[color].values[i];
      starts[source_count++] = 0;
    }
    for (int i = 0; i < painters.count; i++) {
      int at = painters.values[i], paint = classes[PAINT][cell(ground, at)];
      sources[source_count] = at;
      starts[source_count++] = 1 + nearest_cell(at, &holes[paint - 1]);
    }
    Field field = field_for(r, fn, game);
    field.piece = classifications->ball_kinds[color];
    field.dynamic = true;
    field.spare = spare;
    push_costs(&field, sources, starts, source_count, costs);
    for (int i = 0; i < balls[color].count; i++) {
      int at = balls[color].values[i], pushes = costs[at];
      if (pushes == FAR && doors) {
        pushes = distance_at(zx_table_get(ball_fields, zx_number(color + 1)), at);
        if (shut) {
          append(&door_pieces, at);
        }
      }
      total += (GOAL_COST + (pushes < FAR ? pushes : 100)) * (spare ? 8 : 1);
      append(&goals, at);
    }
  }

  bool used_plate[CELLS] = {false}, used_crate[CELLS] = {false};
  int pairs = plates.count < crates.count ? plates.count : crates.count;
  for (int pair = 0; pair < pairs; pair++) {
    int best_plate = -1, best_crate = -1, best = FAR + 1;
    for (int i = 0; i < plates.count; i++) {
      if (used_plate[i]) {
        continue;
      }
      ZxValue field = zx_table_get(plate_fields, zx_number(plates.values[i]));
      ZxValue open = cached_property(fn, field, DISTANCE_OPEN),
              closed = cached_property(fn, field, DISTANCE_SHUT);
      for (int j = 0; j < crates.count; j++) {
        if (used_crate[j]) {
          continue;
        }
        int first = distance_at(open, crates.values[j]),
            second = distance_at(closed, crates.values[j]);
        int pushes = first < second ? first : second;
        if (pushes < best) {
          best_plate = i;
          best_crate = j;
          best = pushes;
        }
      }
    }
    used_plate[best_plate] = true;
    used_crate[best_crate] = true;
    total += GOAL_COST + (best < FAR ? best : 100);
    ZxValue field = zx_table_get(plate_fields, zx_number(plates.values[best_plate]));
    if (shut && best < FAR &&
        distance_at(cached_property(fn, field, DISTANCE_SHUT),
                    crates.values[best_crate]) == FAR) {
      append(&door_pieces, crates.values[best_crate]);
    }
  }
  for (int i = 0; i < plates.count; i++) {
    if (!used_plate[i]) {
      total += GOAL_COST + nearest_cell(plates.values[i], &crates);
    }
    append(&goals, plates.values[i]);
  }
  for (int i = 0; i < rests.count; i++) {
    total += GOAL_COST + nearest_cell(rests.values[i], &rings);
    append(&goals, rests.values[i]);
  }
  for (int i = 0; i < stars.count; i++) {
    int steps = nearest_cell(stars.values[i], &stars);
    total += (GOAL_COST + (steps > 0 ? steps - 1 : 0)) * (spare ? 4 : 1);
    append(&goals, stars.values[i]);
  }

  if (shut) {
    ZxValue areas = cached_property(fn, terrain, DISTANCE_AREAS);
    int area = area_at(areas, player);
    bool needed = door_pieces.count > 0;
    for (int i = 0; i < goals.count; i++) {
      int goal = goals.values[i];
      if (area_at(areas, goal) == area) {
        continue;
      }
      needed = true;
      int best = FAR, closest = -1;
      for (int j = 0; j < crates.count; j++) {
        int at = crates.values[j], steps = taxicab(goal, at);
        if (steps < best) {
          best = steps;
          closest = at;
        }
      }
      for (int color = 0; color < 6; color++) {
        for (int j = 0; j < balls[color].count; j++) {
          int at = balls[color].values[j], steps = taxicab(goal, at);
          if (steps < best) {
            best = steps;
            closest = at;
          }
        }
      }
      if (closest >= 0) {
        append(&door_pieces, closest);
      }
    }
    for (int i = 0; i < homes.count; i++) {
      if (area_at(areas, homes.values[i]) == area) {
        continue;
      }
      needed = true;
      for (int j = 0; j < crates.count; j++) {
        append(&door_pieces, crates.values[j]);
      }
      break;
    }
    if (needed) {
      int pushes = FAR;
      ZxValue switches = cached_property(fn, terrain, DISTANCE_SWITCH);
      for (int i = 0; i < door_pieces.count; i++) {
        int steps = distance_at(switches, door_pieces.values[i]);
        if (steps < pushes) {
          pushes = steps;
        }
      }
      total += GOAL_COST * 8 + (pushes < FAR ? pushes : 100);
    }
  }

  if (targets.count) {
    bool rows[20] = {false}, columns[12] = {false}, seen[CELLS] = {false};
    int row_count = 0, column_count = 0;
    ZxValue stops = cached_property(fn, config, DISTANCE_SHOTSTOPS);
    for (int i = 0; i < targets.count; i++) {
      int target = targets.values[i], row = target / 12, column = target % 12;
      if (!rows[row]) {
        rows[row] = true;
        row_count++;
      }
      if (!columns[column]) {
        columns[column] = true;
        column_count++;
      }
      if (!(powers & 8)) {
        continue;
      }
      for (int side = 0; side < 4; side++) {
        int at = neighbor(target, side);
        while (at >= 0) {
          ZxValue shot_args[] = {game, zx_number(at)};
          if (zx_truth(zx_call(r, stops, shot_args, 2))) {
            break;
          }
          ZxValue floor_args[] = {game, zx_number(at), zx_number(10)};
          if (!seen[at] && !cell(objects, at) &&
              zx_truth(zx_call(r, fn.heap->items[0], floor_args, 3))) {
            seen[at] = true;
            append(&ammunition, at);
          }
          at = neighbor(at, side);
        }
      }
    }
    for (int i = 0; i < ammunition.count; i++) {
      append(&goals, ammunition.values[i]);
    }
    total += GOAL_COST * (row_count < column_count ? row_count : column_count) +
             (ammunition.count ? 0 : FAR);
  }
  CellList *destinations = goals.count ? &goals : &homes;
  if (spare && destinations->count) {
    Field field = field_for(r, fn, game);
    field.dynamic = true;
    field.spare = true;
    int costs[CELLS], previous[CELLS];
    walk_costs(&field, player, 4, costs, previous);
    int best = FAR;
    for (int i = 0; i < destinations->count; i++) {
      int steps = costs[destinations->values[i]];
      if (steps < best) {
        best = steps;
      }
    }
    total += best < FAR ? best : 100;
  } else if (!spare) {
    total += nearest_cell(player, destinations);
  }
  return zx_number(total);
}

static void mark_walk(bool focused[CELLS], const int costs[CELLS],
                      const int previous[CELLS], int at) {
  if (at < 0 || costs[at] >= FAR) {
    return;
  }
  for (int step = 0; step < CELLS; step++) {
    focused[at] = true;
    int from = previous[at];
    if (from < 0 || from == at) {
      return;
    }
    at = from;
  }
}

static void mark_pushes(Field *field, bool focused[CELLS], const int walking[CELLS],
                        const int previous[CELLS], int at, const int *sources,
                        const int *starts, int source_count) {
  if (!source_count) {
    return;
  }
  int costs[CELLS];
  push_costs(field, sources, starts, source_count, costs);
  for (int step = 0; step < CELLS; step++) {
    focused[at] = true;
    for (int i = 0; i < source_count; i++) {
      if (sources[i] == at) {
        return;
      }
    }
    int best = -1, support = -1, best_cost = FAR, access = FAR;
    for (int side = 0; side < 4; side++) {
      int to = neighbor(at, side), behind = neighbor(at, (side + 2) % 4);
      if (to < 0 || behind < 0 || costs[to] >= costs[at] || !allows(field, to, 0) ||
          !allows(field, behind, 1)) {
        continue;
      }
      int pushes = costs[to] + 1;
      if (field->objects[at] && field->objects[at] != field->piece) {
        pushes += 3;
      }
      if (field->objects[behind]) {
        pushes += 3;
      }
      if (pushes < best_cost || (pushes == best_cost && walking[behind] < access)) {
        best = to;
        support = behind;
        best_cost = pushes;
        access = walking[behind];
      }
    }
    if (best < 0) {
      mark_walk(focused, walking, previous, at);
      return;
    }
    mark_walk(focused, walking, previous, support);
    focused[support] = true;
    at = best;
  }
}

static ZxValue focus(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 2 || args[0].type != ZX_TABLE || args[1].type != ZX_TABLE) {
    zx_error("Shovey focus requires a board and prepared terrain");
  }
  if (!zx_truth(cached_property(fn, args[1], DISTANCE_SPARE))) {
    return zx_void();
  }
  ZxValue game = args[0], config = fn.heap->items[4];
  Field walking_field = field_for(r, fn, game);
  walking_field.dynamic = true;
  walking_field.spare = true;
  int walking[CELLS], previous[CELLS];
  walk_costs(&walking_field, (int)cached_property(fn, game, DISTANCE_PLAYER).number, 8,
             walking, previous);
  const int(*classes)[256] = walking_field.classifications->classes;
  bool focused[CELLS] = {false};
  int crates[CELLS], plates[CELLS], switches[CELLS], rests[CELLS], targets[CELLS];
  int crate_count = 0, plate_count = 0, switch_count = 0, rest_count = 0,
      target_count = 0;
  int remaining =
      (int)zx_call(r, cached_property(fn, config, DISTANCE_REMAINING), &game, 1).number;
  for (int at = 0; at < CELLS; at++) {
    int ground = walking_field.ground[at], object = walking_field.objects[at];
    if (ground == 21 || ground == 56 || object == 19 || object == 40 ||
        classes[LEVER][ground] || (!remaining && classes[HOME][ground])) {
      mark_walk(focused, walking, previous, at);
    }
    if (classes[CRATE][object]) {
      crates[crate_count++] = at;
    }
    if (ground == 18 && !classes[CRATE][object]) {
      plates[plate_count++] = at;
    }
    if (ground == 13 && !object) {
      switches[switch_count++] = at;
    }
    if (classes[COLOR_GOAL][ground]) {
      rests[rest_count++] = at;
    }
    if (object == 28) {
      targets[target_count++] = at;
    }
  }
  for (int at = 0; at < CELLS; at++) {
    int object = walking_field.objects[at], color = classes[BALL][object];
    if (color <= 0 && !classes[COLOR_BLOCK][object]) {
      continue;
    }
    int sources[CELLS], starts[CELLS], source_count = 0;
    if (color > 0) {
      /* The original ordered search focuses the ball itself. Its estimated
         push path must not make every spare crate on that path cheap. */
      focused[at] = true;
      continue;
    } else {
      for (int i = 0; i < rest_count; i++) {
        sources[i] = rests[i];
        starts[i] = 0;
      }
      source_count = rest_count;
    }
    Field field = field_for(r, fn, game);
    field.dynamic = true;
    field.spare = true;
    field.piece = object;
    mark_pushes(&field, focused, walking, previous, at, sources, starts, source_count);
  }
  if (target_count) {
    int powers = (int)cached_property(fn, game, DISTANCE_POWERS).number;
    if (!(powers & 8)) {
      for (int at = 0; at < CELLS; at++) {
        if (walking_field.ground[at] == 26) {
          mark_walk(focused, walking, previous, at);
        }
      }
    } else {
      bool seen[CELLS] = {false};
      ZxValue stops = cached_property(fn, config, DISTANCE_SHOTSTOPS);
      for (int i = 0; i < target_count; i++) {
        for (int side = 0; side < 4; side++) {
          int at = neighbor(targets[i], side);
          while (at >= 0) {
            ZxValue shot_args[] = {game, zx_number(at)};
            if (zx_truth(zx_call(r, stops, shot_args, 2))) {
              break;
            }
            ZxValue floor_args[] = {game, zx_number(at), zx_number(10)};
            if (!seen[at] && !walking_field.objects[at] &&
                zx_truth(zx_call(r, fn.heap->items[0], floor_args, 3))) {
              seen[at] = true;
              mark_walk(focused, walking, previous, at);
            }
            at = neighbor(at, side);
          }
        }
      }
    }
  }
  for (int set = 0; set < 2; set++) {
    int *destinations = set ? switches : plates;
    int destination_count = set ? switch_count : plate_count;
    if (!destination_count) {
      continue;
    }
    int starts[CELLS] = {0}, costs[CELLS];
    Field field = field_for(r, fn, game);
    field.dynamic = true;
    field.spare = true;
    field.piece = 9;
    push_costs(&field, destinations, starts, destination_count, costs);
    int best = -1, pushes = FAR;
    for (int i = 0; i < crate_count; i++) {
      if (costs[crates[i]] < pushes) {
        best = crates[i];
        pushes = costs[best];
      }
    }
    if (best >= 0) {
      mark_pushes(&field, focused, walking, previous, best, destinations, starts,
                  destination_count);
    }
  }
  ZxValue result = zx_table(r, 239, 2);
  ZxRoots roots = {r->roots, &result, 1};
  r->roots = &roots;
  for (int at = 0; at < CELLS; at++) {
    if (focused[at]) {
      zx_table_set(r, result, zx_number(at), zx_boolean(true));
    }
  }
  r->roots = roots.parent;
  return result;
}

ZxValue shovey_bind_distances(ZxRuntime *r, ZxValue self, const ZxValue *args,
                              size_t count) {
  (void)self;
  if (count != 5) {
    zx_error("Shovey distance fields require the production floor rules");
  }
  Classifications *data = calloc(1, sizeof *data);
  if (!data) {
    zx_error("out of memory");
  }
  for (int classification = 0; classification < CLASS_COUNT; classification++) {
    ZxValue kinds = zx_table_get_text(r, args[4], class_names[classification]);
    for (int kind = 0; kind < 256; kind++) {
      data->classes[classification][kind] = cell(kinds, kind);
    }
  }
  ZxValue ball_kinds = zx_table_get_text(r, args[4], "ballForColor");
  for (int color = 0; color < 6; color++) {
    data->ball_kinds[color] = cell(ball_kinds, color + 1);
  }
  ZxValue optimistic = zx_table_get_text(r, args[4], "optimistic");
  ZxValue dynamic_floor = zx_table_get_text(r, args[4], "dynamicFloor");
  ZxValue floor_permissions = zx_table_get_text(r, args[4], "floorPermissions");
  for (int kind = 0; kind < 256; kind++) {
    data->dynamic_floor[kind] = zx_truth(zx_table_get(dynamic_floor, zx_number(kind)));
    if (!data->dynamic_floor[kind]) {
      ZxValue permissions = zx_table_get(floor_permissions, zx_number(kind));
      for (int piece = 0; piece < 256; piece++) {
        data->floor_permissions[kind][piece] =
            zx_truth(zx_table_get(permissions, zx_number(piece)));
      }
    }
    data->positional[kind] = zx_truth(zx_table_get(args[3], zx_number(kind)));
    data->optimistic[kind] = zx_truth(zx_table_get(optimistic, zx_number(kind)));
  }
  ZxValue values[4] = {zx_void(), zx_void(), zx_void(), zx_void()};
  ZxRoots roots = {r->roots, values, 4};
  r->roots = &roots;
  values[2] = zx_userdata(r, &classifications_class, data, zx_void());
  values[0] = zx_table(r, 0, 4);
  values[3] = zx_table(r, DISTANCE_KEY_COUNT, 0);
  for (int key = 0; key < DISTANCE_KEY_COUNT; key++) {
    zx_table_set(r, values[3], zx_number(key + 1), zx_utf8(r, distance_names[key]));
  }
  ZxValue captures[] = {args[0], args[1],   args[2],  args[3],
                        args[4], values[2], values[3]};
  values[1] = zx_native_closure(r, push_field, captures, 7);
  zx_table_set(r, values[0], zx_utf8(r, "pushField"), values[1]);
  values[1] = zx_native_closure(r, walk_field, captures, 7);
  zx_table_set(r, values[0], zx_utf8(r, "walkField"), values[1]);
  values[1] = zx_native_closure(r, score, captures, 7);
  zx_table_set(r, values[0], zx_utf8(r, "score"), values[1]);
  values[1] = zx_native_closure(r, focus, captures, 7);
  zx_table_set(r, values[0], zx_utf8(r, "focus"), values[1]);
  r->roots = roots.parent;
  return values[0];
}
