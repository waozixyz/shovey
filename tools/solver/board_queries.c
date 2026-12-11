/* Fixed-board queries used by the native search. Classifications come from
   the production rules. Stateful shadow and shooter actions still use those
   rules after a fast scan proves that the action has an actor to update. */
#include "zx/runtime.h"
#include <stddef.h>
#include <stdbool.h>
#include <stdlib.h>

enum { CELLS = 240 };

enum {
  QUERY_DATA,
  SHADOW_STEP,
  SHOOTERS_STEP,
  FLOOR_ALLOWS,
  ACTION_CONFIG,
  GAME_KEYS,
  CAPTURE_COUNT
};

typedef struct {
  int lever_color[256], moss_color[256], button_color[256], gate_color[256];
  bool lever_active[256], shooter[256], dynamic_floor[256], floor_permissions[256][256];
  bool decor_floor[256], lever[256];
  bool movable[256], crate[256], color_block[256], closed_door[256], home[256],
      drop[256], portal[256];
  bool color_goal[256], goal_done[256][256], gate_starts_open[256];
  int arrow[256], ball[256], pit[256], paint[256], ball_kind[7];
} Queries;

static const ZxClass query_class = {"Shovey solver queries", free, NULL};

static Queries *query_data(ZxValue fn) {
  return zx_userdata_data(fn.heap->items[QUERY_DATA], &query_class);
}

enum {
  LEVEL,
  PLAYER,
  DIRECTION,
  FINALE_LEVEL,
  POWERS,
  KEYS,
  MOVES,
  TELEPORTS,
  WON,
  LOST,
  TILES,
  DECORATIONS,
  GROUND,
  OBJECTS,
  LIGHT_FROM,
  KEY_COUNT
};

static const char *const game_names[KEY_COUNT] = {
    "level", "player",      "direction", "finale_level", "powers",
    "keys",  "moves",       "teleports", "won",          "lost",
    "tiles", "decorations", "ground",    "objects",      "light_from"};

static ZxValue game_key(ZxValue fn, int key) {
  return fn.heap->items[GAME_KEYS].heap->items[key];
}

static ZxValue game_property(ZxValue fn, ZxValue game, int key) {
  return zx_table_get(game, game_key(fn, key));
}

static int integer(ZxValue table, int key) {
  if (key > 0 && table.type == ZX_TABLE && (size_t)key <= table.heap->length) {
    return (int)table.heap->items[key - 1].number;
  }
  return (int)zx_table_get(table, zx_number(key)).number;
}

static ZxValue levers_active(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                             size_t count) {
  (void)r;
  if (count != 2) {
    zx_error("lever query requires a board and color");
  }
  ZxValue ground = game_property(fn, args[0], GROUND);
  int color = (int)args[1].number;
  Queries *data = query_data(fn);
  for (int at = 0; at < CELLS; at++) {
    int kind = integer(ground, at);
    if (data->lever_color[kind] == color && data->lever_active[kind]) {
      return zx_boolean(1);
    }
  }
  return zx_boolean(0);
}

static ZxValue door_open(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  (void)r;
  if (count != 2) {
    zx_error("door query requires a board and cell");
  }
  int position = (int)args[1].number;
  ZxValue objects = game_property(fn, args[0], OBJECTS);
  if (integer(objects, position)) {
    return zx_boolean(1);
  }
  ZxValue ground = game_property(fn, args[0], GROUND);
  Queries *data = query_data(fn);
  int color = data->moss_color[integer(ground, position)];
  if (color < 0) {
    return zx_boolean(0);
  }
  for (int at = 0; at < CELLS; at++) {
    if (data->button_color[integer(ground, at)] == color && integer(objects, at)) {
      return zx_boolean(1);
    }
  }
  return zx_boolean(0);
}

static ZxValue shadow_step(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                           size_t count) {
  if (count != 2) {
    zx_error("shadow action requires a board and direction");
  }
  ZxValue objects = game_property(fn, args[0], OBJECTS);
  for (int at = 0; at < CELLS; at++) {
    if (integer(objects, at) == 40) {
      return zx_call(r, fn.heap->items[SHADOW_STEP], args, count);
    }
  }
  return zx_void();
}

static ZxValue shooters_step(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                             size_t count) {
  if (count != 1) {
    zx_error("shooter action requires a board");
  }
  Queries *data = query_data(fn);
  ZxValue ground = game_property(fn, args[0], GROUND);
  for (int at = 0; at < CELLS; at++) {
    if (data->shooter[integer(ground, at)]) {
      return zx_call(r, fn.heap->items[SHOOTERS_STEP], args, count);
    }
  }
  return zx_void();
}

static ZxValue floor_allows(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                            size_t count) {
  if (count != 3) {
    zx_error("floor query requires a board, cell and piece");
  }
  int at = (int)args[1].number;
  if (at < 0 || at >= CELLS) {
    return zx_boolean(0);
  }
  ZxValue ground = game_property(fn, args[0], GROUND);
  int kind = integer(ground, at), object = (int)args[2].number;
  Queries *data = query_data(fn);
  if (kind < 0 || kind > 255 || object < 0 || object > 255) {
    return zx_call(r, fn.heap->items[FLOOR_ALLOWS], args, count);
  }
  if (kind == 26) {
    return zx_boolean(object == 10 &&
                      !((int)game_property(fn, args[0], POWERS).number & 8));
  }
  if (data->moss_color[kind] >= 0) {
    ZxValue door_args[] = {args[0], args[1]};
    return door_open(r, fn, door_args, 2);
  }
  if (data->gate_color[kind] >= 0) {
    ZxValue objects = game_property(fn, args[0], OBJECTS);
    if (integer(objects, at) || game_property(fn, args[0], PLAYER).number == at) {
      return zx_boolean(true);
    }
    int color = data->gate_color[kind];
    bool active = false;
    for (int source = 0; source < CELLS; source++) {
      int lever = integer(ground, source);
      if (data->lever_color[lever] == color && data->lever_active[lever]) {
        active = true;
        break;
      }
    }
    return zx_boolean(data->gate_starts_open[kind] != active);
  }
  if (data->dynamic_floor[kind]) {
    return zx_call(r, fn.heap->items[FLOOR_ALLOWS], args, count);
  }
  return zx_boolean(data->floor_permissions[kind][object]);
}

static int neighbor(int at, int side);

/* The same promised walker-only transition as the Lua adapter. Complex
   moves still run in ShoveyMove; a negative result makes no prediction. */
static ZxValue plain_step(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 4) {
    zx_error("plain step requires a board, direction and actors");
  }
  int powers = (int)game_property(fn, args[0], POWERS).number;
  if (powers & (1 | 2 | 16)) {
    return zx_number(-1);
  }
  int player = (int)game_property(fn, args[0], PLAYER).number;
  int direction = (int)args[1].number, to = -1;
  if (direction == 0 && player % 12 > 0) {
    to = player - 1;
  }
  if (direction == 1 && player >= 12) {
    to = player - 12;
  }
  if (direction == 2 && player % 12 < 11) {
    to = player + 1;
  }
  if (direction == 3 && player < 228) {
    to = player + 12;
  }
  int facing = powers & 8 ? direction : 0;
  if (to < 0) {
    return zx_number(player * 4 + facing);
  }
  ZxValue ground = game_property(fn, args[0], GROUND);
  int kind = integer(ground, to);
  Queries *data = query_data(fn);
  bool keyed = kind == 34 && game_property(fn, args[0], KEYS).number > 0;
  ZxValue permission_args[] = {args[0], zx_number(to), zx_number(10)};
  if (!data->lever[kind] && !keyed &&
      !zx_truth(floor_allows(r, fn, permission_args, 3))) {
    return zx_number(player * 4 + facing);
  }
  ZxValue objects = game_property(fn, args[0], OBJECTS);
  int object = integer(objects, to);
  if (object && object != 40 && !data->lever[kind] && !keyed) {
    int target = neighbor(to, direction);
    if (!data->movable[object] || target < 0 || integer(objects, target)) {
      return zx_number(player * 4 + facing);
    }
    int target_kind = integer(ground, target), arrow = data->arrow[target_kind];
    bool breaks = (object == 72 && target_kind == 62) ||
                  (data->crate[object] && target_kind == 64);
    ZxValue push_args[] = {args[0], zx_number(target), zx_number(object)};
    if (!breaks && ((arrow >= 0 && arrow != direction) ||
                    (arrow < 0 && !zx_truth(floor_allows(r, fn, push_args, 3))))) {
      return zx_number(player * 4 + facing);
    }
  }
  if (zx_truth(args[2]) || zx_truth(args[3]) ||
      (kind && kind != 70 && !data->decor_floor[kind]) || integer(objects, to) ||
      integer(ground, player) == 71) {
    return zx_number(-1);
  }
  /* Crossing empty ice changes only the walker. Predict the complete slide
     so the region search need not copy and encode all 725 state bytes for
     every ice square. Any landing with effects or a push uses ShoveyMove. */
  while (kind == 70) {
    int next = neighbor(to, direction);
    if (next < 0) {
      break;
    }
    int next_kind = integer(ground, next);
    if (integer(objects, next) || data->lever[next_kind]) {
      return zx_number(-1);
    }
    ZxValue next_args[] = {args[0], zx_number(next), zx_number(10)};
    if (!zx_truth(floor_allows(r, fn, next_args, 3))) {
      break;
    }
    if (next_kind && next_kind != 70 && !data->decor_floor[next_kind]) {
      return zx_number(-1);
    }
    to = next;
    kind = next_kind;
  }
  return zx_number(to * 4 + facing);
}

/* Movement is the fixed-board C port of rules.ShoveyPush/Step/Move. Keep the
   ordering of mutations identical: floor entry precedes pushes, portal scans
   use columns first, and a key door opens without consuming a walking move. */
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

static int property(ZxValue fn, ZxValue game, int key) {
  return (int)game_property(fn, game, key).number;
}

static void set_cell(ZxRuntime *r, ZxValue layer, int at, int value) {
  if (at > 0 && layer.type == ZX_TABLE && (size_t)at <= layer.heap->length) {
    layer.heap->items[at - 1] = zx_number(value);
  } else {
    zx_table_set(r, layer, zx_number(at), zx_number(value));
  }
}

static void set_property(ZxRuntime *r, ZxValue fn, ZxValue game, int key, int value) {
  zx_table_set(r, game, game_key(fn, key), zx_number(value));
}

static void set_flag(ZxRuntime *r, ZxValue fn, ZxValue game, int key, bool value) {
  zx_table_set(r, game, game_key(fn, key), zx_boolean(value));
}

static ZxValue effect(ZxRuntime *r, ZxValue fn, const char *name, ZxValue game,
                      int argument, size_t count) {
  ZxValue args[] = {game, zx_number(argument)};
  ZxValue callback = zx_table_get_text(r, fn.heap->items[ACTION_CONFIG], name);
  return zx_call(r, callback, args, count);
}

static ZxValue remaining(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 1) {
    zx_error("remaining goals require a board");
  }
  Queries *data = query_data(fn);
  ZxValue ground = game_property(fn, args[0], GROUND);
  ZxValue objects = game_property(fn, args[0], OBJECTS);
  int goals = 0;
  for (int at = 0; at < CELLS; at++) {
    int kind = integer(ground, at), object = integer(objects, at);
    if (data->ball[object] > 0 || object == 19 || object == 28 || object == 40 ||
        kind == 21 || kind == 56 || (kind == 18 && !data->crate[object]) ||
        (data->color_goal[kind] && !data->goal_done[kind][object]) || kind == 29 ||
        kind == 30 ||
        (kind == 156 && !zx_truth(effect(r, fn, "laserLit", args[0], at, 2)))) {
      goals++;
    }
  }
  return zx_number(goals);
}

static bool entry_allowed(ZxRuntime *r, ZxValue fn, ZxValue game, ZxValue ground,
                          int to, int object, int direction) {
  if (to < 0 || to >= CELLS) {
    return false;
  }
  Queries *data = query_data(fn);
  int arrow = data->arrow[integer(ground, to)];
  if (arrow >= 0) {
    return arrow == direction;
  }
  ZxValue args[] = {game, zx_number(to), zx_number(object)};
  return zx_truth(floor_allows(r, fn, args, 3));
}

static bool push(ZxRuntime *r, ZxValue fn, ZxValue game, int from, int direction) {
  Queries *data = query_data(fn);
  ZxValue objects = game_property(fn, game, OBJECTS);
  ZxValue ground = game_property(fn, game, GROUND);
  int object = integer(objects, from), to = neighbor(from, direction);
  if (!data->movable[object] || object == 40 || to == property(fn, game, PLAYER)) {
    return false;
  }
  if (object == 72 && to >= 0 && integer(ground, to) == 62 && !integer(objects, to)) {
    set_cell(r, objects, from, 0);
    set_cell(r, ground, to, 0);
    set_cell(r, game_property(fn, game, TILES), to, 0);
    return true;
  }
  if (data->crate[object] && to >= 0 && integer(ground, to) == 64 &&
      !integer(objects, to)) {
    set_cell(r, objects, from, 0);
    set_cell(r, ground, to, 149);
    return true;
  }
  if (to < 0 || integer(objects, to) ||
      !entry_allowed(r, fn, game, ground, to, object, direction)) {
    return false;
  }
  int kind = integer(ground, to);
  set_cell(r, objects, from, 0);
  if (kind == 42) {
    set_cell(r, ground, to, 23);
  }
  int color = data->ball[object];
  int pit = data->pit[kind];
  if (color > 0 && pit == color) {
    return true;
  }
  int paint = data->paint[kind];
  if (paint > 0 && color > 0) {
    object = data->ball_kind[paint];
    set_cell(r, ground, to, 0);
  }
  if (data->color_block[object]) {
    int last = object <= 38 ? 38 : 55;
    object = object == last ? last - 2 : object + 1;
  }
  set_cell(r, objects, to, object);
  if (object == 19) {
    bool touching = false;
    for (int side = 0; side < 4; side++) {
      int adjacent = neighbor(to, side);
      if (adjacent >= 0 && integer(objects, adjacent) == 19) {
        touching = true;
        set_cell(r, objects, adjacent, 0);
      }
    }
    if (touching) {
      set_cell(r, objects, to, 0);
    }
  }
  return true;
}

static void toggle_levers(ZxRuntime *r, ZxValue fn, ZxValue game, int color) {
  Queries *data = query_data(fn);
  ZxValue ground = game_property(fn, game, GROUND);
  bool active = true;
  for (int at = 0; at < CELLS; at++) {
    int kind = integer(ground, at);
    if (data->lever_color[kind] == color && data->lever_active[kind]) {
      active = false;
      break;
    }
  }
  for (int at = 0; at < CELLS; at++) {
    int kind = integer(ground, at);
    if (data->lever_color[kind] == color && data->lever_active[kind] != active) {
      set_cell(r, ground, at, kind + (active ? 1 : -1));
    }
  }
}

static bool step(ZxRuntime *r, ZxValue fn, ZxValue game, int direction) {
  int from = property(fn, game, PLAYER), to = neighbor(from, direction);
  if (to < 0) {
    return false;
  }
  Queries *data = query_data(fn);
  ZxValue ground = game_property(fn, game, GROUND);
  ZxValue objects = game_property(fn, game, OBJECTS);
  int kind = integer(ground, to);
  if (data->lever[kind]) {
    toggle_levers(r, fn, game, data->lever_color[kind]);
    set_property(r, fn, game, MOVES, property(fn, game, MOVES) + 1);
    shooters_step(r, fn, &game, 1);
    return true;
  }
  int keys = property(fn, game, KEYS);
  if (kind == 34 && keys > 0) {
    set_property(r, fn, game, KEYS, keys - 1);
    set_cell(r, ground, to, 0);
    return true;
  }
  if (!entry_allowed(r, fn, game, ground, to, 10, direction)) {
    return false;
  }
  int object = integer(objects, to);
  if (object && object != 40 && !push(r, fn, game, to, direction)) {
    return false;
  }
  kind = integer(ground, to);
  if (data->closed_door[kind]) {
    set_cell(r, ground, to, kind + 1);
  }
  set_property(r, fn, game, PLAYER, to);
  ZxValue shadow_args[] = {game, zx_number(direction)};
  shadow_step(r, fn, shadow_args, 2);
  if (kind == 8 || data->portal[kind]) {
    int destination = -1;
    for (int x = 0; x < 12 && destination < 0; x++) {
      for (int y = 0; y < 20; y++) {
        int at = y * 12 + x;
        if (at != to && integer(ground, at) == kind && !integer(objects, at)) {
          destination = at;
          break;
        }
      }
    }
    if (destination >= 0) {
      to = destination;
      set_property(r, fn, game, PLAYER, to);
      shadow_step(r, fn, shadow_args, 2);
      set_property(r, fn, game, TELEPORTS, property(fn, game, TELEPORTS) + 1);
    }
  }
  set_property(r, fn, game, PLAYER, to);
  set_property(r, fn, game, MOVES, property(fn, game, MOVES) + 1);
  if (from != to && integer(ground, from) == 71) {
    set_cell(r, ground, from, 65);
  }
  if (data->drop[kind]) {
    set_flag(r, fn, game, LOST, true);
  }
  int powers = property(fn, game, POWERS);
  if (kind == 11) {
    powers |= 1;
  }
  if (kind == 25 || kind == 26 || kind == 35) {
    powers |= kind == 25 ? 2 : kind == 26 ? 8 : 16;
    set_cell(r, ground, to, 0);
  }
  if (kind == 21 || kind == 56) {
    set_cell(r, ground, to, 0);
  }
  if (kind == 33) {
    set_property(r, fn, game, KEYS, keys + 1);
    set_cell(r, ground, to, 0);
  }
  if (kind == 27) {
    if (powers & 4) {
      set_flag(r, fn, game, LOST, true);
    } else {
      powers |= 4;
    }
  }
  set_property(r, fn, game, POWERS, powers);
  if (kind == 20 || kind == 41) {
    effect(r, fn, "sensor", game, to, 2);
  }
  if (kind == 42) {
    set_cell(r, ground, to, 23);
  }
  if (!integer(ground, to) && (powers & 1)) {
    set_cell(r, ground, to, 11);
  }
  if (data->home[kind] && remaining(r, fn, &game, 1).number == 0) {
    set_flag(r, fn, game, WON, true);
  }
  shooters_step(r, fn, &game, 1);
  return true;
}

static ZxValue push_action(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                           size_t count) {
  if (count != 3) {
    zx_error("push requires a board, cell and direction");
  }
  return zx_boolean(push(r, fn, args[0], (int)args[1].number, (int)args[2].number));
}

static ZxValue step_action(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                           size_t count) {
  if (count != 2) {
    zx_error("step requires a board and direction");
  }
  return zx_boolean(step(r, fn, args[0], (int)args[1].number));
}

static ZxValue move_action(ZxRuntime *r, ZxValue fn, const ZxValue *args,
                           size_t count) {
  if (count != 2) {
    zx_error("move requires a board and direction");
  }
  ZxValue game = args[0];
  int direction = (int)args[1].number;
  if (direction < 0 || direction > 3 || zx_truth(game_property(fn, game, WON)) ||
      zx_truth(game_property(fn, game, LOST)) ||
      property(fn, game, LEVEL) == property(fn, game, FINALE_LEVEL)) {
    return zx_boolean(false);
  }
  Queries *data = query_data(fn);
  int powers = property(fn, game, POWERS);
  if (powers & 2) {
    direction = (direction + 2) % 4;
  }
  set_property(r, fn, game, DIRECTION, direction);
  bool slide = (powers & 16) != 0;
  ZxValue ground = game_property(fn, game, GROUND);
  ZxValue objects = game_property(fn, game, OBJECTS);
  int ahead = neighbor(property(fn, game, PLAYER), direction);
  bool pushing =
      ahead >= 0 && ((integer(objects, ahead) && integer(objects, ahead) != 40) ||
                     data->lever[integer(ground, ahead)]);
  bool changed = step(r, fn, game, direction);
  if (changed && !pushing) {
    bool visited[CELLS] = {false};
    int player = property(fn, game, PLAYER);
    while (!zx_truth(game_property(fn, game, WON)) &&
           !zx_truth(game_property(fn, game, LOST)) && !visited[player]) {
      if (!slide && integer(ground, player) != 70) {
        break;
      }
      visited[player] = true;
      int next = neighbor(player, direction);
      bool stop =
          next >= 0 && ((integer(objects, next) && integer(objects, next) != 40) ||
                        data->lever[integer(ground, next)]);
      if (!step(r, fn, game, direction) || stop) {
        break;
      }
      player = property(fn, game, PLAYER);
    }
  }
  return zx_boolean(changed);
}

ZxValue shovey_bind_queries(ZxRuntime *r, ZxValue self, const ZxValue *args,
                            size_t count) {
  (void)self;
  if (count != 13) {
    zx_error("Shovey board queries require their production classifications");
  }
  Queries *data = calloc(1, sizeof *data);
  if (!data) {
    zx_error("out of memory");
  }
  for (int kind = 0; kind < 256; kind++) {
    data->lever_color[kind] = integer(args[0], kind);
    data->lever_active[kind] = zx_truth(zx_table_get(args[1], zx_number(kind)));
    data->moss_color[kind] = integer(args[2], kind);
    data->button_color[kind] = integer(args[3], kind);
    data->shooter[kind] = zx_truth(zx_table_get(args[4], zx_number(kind)));
    static const char *const bool_names[] = {
        "movable", "crate", "colorBlock", "closedDoor", "home", "drop", "portal"};
    bool *bool_fields[] = {data->movable,     data->crate, data->color_block,
                           data->closed_door, data->home,  data->drop,
                           data->portal};
    for (size_t field = 0; field < 7; field++) {
      bool_fields[field][kind] = zx_truth(zx_table_get(
          zx_table_get_text(r, args[12], bool_names[field]), zx_number(kind)));
    }
    data->gate_color[kind] = integer(zx_table_get_text(r, args[12], "gateColor"), kind);
    data->gate_starts_open[kind] = zx_truth(zx_table_get(
        zx_table_get_text(r, args[12], "gateStartsOpen"), zx_number(kind)));
    data->arrow[kind] = integer(zx_table_get_text(r, args[12], "arrow"), kind);
    data->color_goal[kind] = zx_truth(
        zx_table_get(zx_table_get_text(r, args[12], "colorGoal"), zx_number(kind)));
    if (data->color_goal[kind]) {
      ZxValue done =
          zx_table_get(zx_table_get_text(r, args[12], "goalDone"), zx_number(kind));
      for (int object = 0; object < 256; object++) {
        data->goal_done[kind][object] = zx_truth(zx_table_get(done, zx_number(object)));
      }
    }
    data->pit[kind] = integer(zx_table_get_text(r, args[12], "pit"), kind);
    data->ball[kind] = integer(zx_table_get_text(r, args[12], "ball"), kind);
    data->paint[kind] = integer(zx_table_get_text(r, args[12], "paint"), kind);
    data->decor_floor[kind] = zx_truth(zx_table_get(args[10], zx_number(kind)));
    data->lever[kind] = zx_truth(zx_table_get(args[11], zx_number(kind)));
    data->dynamic_floor[kind] = zx_truth(zx_table_get(args[8], zx_number(kind)));
    if (!data->dynamic_floor[kind]) {
      ZxValue permissions = zx_table_get(args[7], zx_number(kind));
      for (int object = 0; object < 256; object++) {
        data->floor_permissions[kind][object] =
            zx_truth(zx_table_get(permissions, zx_number(object)));
      }
    }
  }
  ZxValue ball_kinds = zx_table_get_text(r, args[12], "ballForColor");
  for (int color = 1; color <= 6; color++) {
    data->ball_kind[color] = integer(ball_kinds, color);
  }
  ZxValue values[] = {zx_void(), zx_void(), zx_void(), zx_void()};
  ZxRoots roots = {r->roots, values, 4};
  r->roots = &roots;
  values[2] = zx_userdata(r, &query_class, data, zx_void());
  values[0] = zx_table(r, 0, 10);
  values[3] = zx_table(r, KEY_COUNT, 0);
  for (int key = 0; key < KEY_COUNT; key++) {
    zx_table_set(r, values[3], zx_number(key + 1), zx_utf8(r, game_names[key]));
  }
  ZxValue captures[] = {values[2], args[5], args[6], args[9], args[12], values[3]};
  static const char *const names[] = {"ShoveyLeversActive",  "ShoveyDoorOpen",
                                      "ShoveyShadowAdvance", "ShoveyShootersStep",
                                      "ShoveyFloorAllows",   "plainStep",
                                      "ShoveyPush",          "ShoveyStep",
                                      "ShoveyMove",          "ShoveyRemaining"};
  ZxNative functions[] = {levers_active, door_open,  shadow_step, shooters_step,
                          floor_allows,  plain_step, push_action, step_action,
                          move_action,   remaining};
  for (size_t i = 0; i < 10; i++) {
    values[1] = zx_native_closure(r, functions[i], captures, CAPTURE_COUNT);
    zx_table_set(r, values[0], zx_utf8(r, names[i]), values[1]);
  }
  r->roots = roots.parent;
  return values[0];
}
