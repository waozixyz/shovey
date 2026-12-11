/* The app's C search calls the production Lua rules through this adapter.
   No compiler or runtime sources are copied into the application. */
#include "classic_api.h"
#include "zx/runtime.h"
#include <stdlib.h>
#include <string.h>

enum {
  LOAD,
  ENCODE,
  DECODE,
  RESET,
  ACT,
  WON,
  LOST,
  REMAINING,
  PROGRESS,
  WALKER,
  SET_WALKER,
  PLAIN_STEP,
  WASTED_THROW,
  WALKER_FREE,
  DEAD,
  FOCUS,
  ACTION_COST,
  ESTIMATE,
  PUSH_KIND,
  ACTION_FEATURES,
  PLAYER,
  GROUND,
  NEIGHBOR,
  STATE,
  ACTION_MASK,
  BASE_STATE,
  ACTOR_FLAGS,
  NATIVE_PLAIN_STEP,
  NATIVE_MOVE,
  CALLBACK_COUNT
};

static const char *const names[CALLBACK_COUNT] = {
    "load",      "encode",     "decode",          "reset",      "act",
    "won",       "lost",       "remaining",       "progress",   "walker",
    "setWalker", "plainStep",  "wastedThrow",     "walkerFree", "dead",
    "focus",     "actionCost", "estimate",        "pushKind",   "actionFeatures",
    "player",    "ground",     "neighbor",        "state",      "actions",
    "baseState", "actorFlags", "nativePlainStep", "nativeMove"};

static ZxRuntime *runtime;
static ZxValue callbacks[CALLBACK_COUNT];
static ZxValue copy_keys[15];
static ZxValue native_vector;
static ZxValue boards[2];
static int actor_flags;

typedef struct {
  uint8_t bytes[725];
  uint8_t kind_flags[256];
} SearchVector;

static const ZxClass vector_class = {"Shovey search vector", free, NULL};
static const char *const copy_names[15] = {
    "level", "player",      "direction", "finale_level", "powers",
    "keys",  "moves",       "teleports", "won",          "lost",
    "tiles", "decorations", "ground",    "objects",      "light_from"};

static int call(int index, const ZxValue *args, size_t count) {
  ZxValue result = zx_call(runtime, callbacks[index], args, count);
  if (result.type == ZX_BOOLEAN) {
    return result.number != 0;
  }
  return result.type == ZX_NUMBER ? (int)result.number : 0;
}

static int call_number(int index, int number) {
  ZxValue argument = zx_number(number);
  return call(index, &argument, 1);
}

int ClassicApiStateSize(void) {
  return 725;
}

int ClassicApiPlayerByte(void) {
  return 720;
}

int ClassicApiFacingByte(void) {
  return 721;
}

int ClassicApiFacings(void) {
  return 4;
}

int ClassicApiLoad(const uint8_t *hex, int level) {
  ZxValue args[] = {
      zx_lua_string(runtime, (const char *)hex, strlen((const char *)hex)),
      zx_number(level)};
  int loaded = call(LOAD, args, 2);
  if (loaded) {
    boards[0] = zx_call(runtime, callbacks[BASE_STATE], NULL, 0);
    boards[1] = zx_call(runtime, callbacks[STATE], NULL, 0);
    actor_flags = call(ACTOR_FLAGS, NULL, 0);
  }
  return loaded;
}

int ClassicApiEncode(uint8_t *out) {
  /* Read the app's fixed search layout directly, avoiding hundreds of
     temporary one-byte Lua strings on every explored edge. */
  ZxValue state = boards[1];
  for (size_t layer = 0; layer < 3; layer++) {
    ZxValue cells = zx_table_get(state, copy_keys[12 + layer]);
    for (size_t at = 0; at < 240; at++) {
      ZxValue value = at > 0 && cells.type == ZX_TABLE && at <= cells.heap->length
                          ? cells.heap->items[at - 1]
                          : zx_table_get(cells, zx_number((double)at));
      int limit = layer == 2 ? 4 : 255;
      if (value.type != ZX_NUMBER || value.number < 0 || value.number > limit) {
        return 0;
      }
      out[layer * 240 + at] = (uint8_t)value.number;
    }
  }
  static const int scalars[] = {1, 2, 4, 5};
  for (size_t i = 0; i < 4; i++) {
    ZxValue value = zx_table_get(state, copy_keys[scalars[i]]);
    int limit = i == 0 ? 239 : i == 1 ? 3 : 255;
    if (value.type != ZX_NUMBER || value.number < 0 || value.number > limit) {
      return 0;
    }
    out[720 + i] = (uint8_t)value.number;
  }
  if (!(out[722] & 8)) {
    out[721] = 0;
  }
  out[724] = (uint8_t)(zx_truth(zx_table_get(state, copy_keys[8])) +
                       2 * zx_truth(zx_table_get(state, copy_keys[9])));
  return 1;
}

void ClassicApiDecode(const uint8_t *data) {
  SearchVector *vector = zx_userdata_data(native_vector, &vector_class);
  memcpy(vector->bytes, data, sizeof vector->bytes);
  call(DECODE, &native_vector, 1);
  actor_flags = call(ACTOR_FLAGS, NULL, 0);
}

#define NO_ARGUMENT(Name, index)                                                       \
  int ClassicApi##Name(void) {                                                         \
    return call(index, NULL, 0);                                                       \
  }
#define ONE_ARGUMENT(Name, index)                                                      \
  int ClassicApi##Name(int argument) {                                                 \
    return call_number(index, argument);                                               \
  }

NO_ARGUMENT(Remaining, REMAINING)
NO_ARGUMENT(Progress, PROGRESS)
NO_ARGUMENT(Actions, ACTION_MASK)
NO_ARGUMENT(WastedThrow, WASTED_THROW)
NO_ARGUMENT(Dead, DEAD)
NO_ARGUMENT(Estimate, ESTIMATE)
ONE_ARGUMENT(ActionCost, ACTION_COST)
ONE_ARGUMENT(PushKind, PUSH_KIND)
ONE_ARGUMENT(ActionFeatures, ACTION_FEATURES)

void ClassicApiReset(void) {
  call(RESET, NULL, 0);
}

void ClassicApiFocus(void) {
  call(FOCUS, NULL, 0);
}

int ClassicApiAct(int action) {
  if (action >= 0 && action < 4) {
    ZxValue args[] = {boards[1], zx_number(action)};
    return call(NATIVE_MOVE, args, 2);
  }
  return call_number(ACT, action);
}

int ClassicApiWon(void) {
  return zx_truth(zx_table_get(boards[1], copy_keys[8]));
}

int ClassicApiLost(void) {
  return zx_truth(zx_table_get(boards[1], copy_keys[9]));
}

int ClassicApiPlayer(void) {
  return (int)zx_table_get(boards[1], copy_keys[1]).number;
}

int ClassicApiWalker(void) {
  int facing = (int)zx_table_get(boards[1], copy_keys[4]).number & 8
                   ? (int)zx_table_get(boards[1], copy_keys[2]).number
                   : 0;
  return ClassicApiPlayer() * 4 + facing;
}

int ClassicApiGround(int at) {
  return (int)zx_table_get(zx_table_get(boards[1], copy_keys[12]), zx_number(at))
      .number;
}

int ClassicApiWalkerFree(int action) {
  return action == 5 && call_number(WALKER_FREE, action);
}

int ClassicApiPlainStep(int direction) {
  ZxValue args[] = {boards[0], zx_number(direction), zx_boolean(actor_flags & 1),
                    zx_boolean(actor_flags & 2)};
  return call(NATIVE_PLAIN_STEP, args, 4);
}

void ClassicApiSetWalker(int walker) {
  zx_table_set(runtime, boards[0], copy_keys[1], zx_number(walker / 4));
  zx_table_set(runtime, boards[0], copy_keys[2], zx_number(walker % 4));
}

int ClassicApiNeighbor(int at, int direction) {
  ZxValue args[] = {zx_number(at), zx_number(direction)};
  return call(NEIGHBOR, args, 2);
}

/* Copy the five fixed Shovey board layers at the C boundary. The search
   restores these snapshots for each edge; executing 1,200 Lua assignments
   for each reset otherwise dominates the existing search budget. */
static ZxValue copy_state(ZxRuntime *r, ZxValue self, const ZxValue *args,
                          size_t count) {
  (void)self;
  if ((count != 1 && count != 2) || args[0].type != ZX_TABLE) {
    zx_error("Shovey state copy requires a game");
  }
  ZxValue values[] = {
      count == 2 && args[1].type == ZX_TABLE ? args[1] : zx_table(r, 0, 24), zx_void()};
  ZxRoots roots = {r->roots, values, 2};
  r->roots = &roots;
  for (int i = 0; i < 10; i++) {
    zx_table_set(r, values[0], copy_keys[i], zx_table_get(args[0], copy_keys[i]));
  }
  for (int i = 10; i < 15; i++) {
    ZxValue source = zx_table_get(args[0], copy_keys[i]);
    values[1] = zx_table_get(values[0], copy_keys[i]);
    if (values[1].type != ZX_TABLE) {
      values[1] = zx_table(r, 239, 2);
      zx_table_set(r, values[0], copy_keys[i], values[1]);
    }
    if (source.heap->length == 239 && values[1].heap->length == 239) {
      /* Shovey layers have numeric keys 0..239. Lua stores 1..239 in
         the array part and zero in the hash part. These cells contain
         only numbers, so an existing snapshot needs no new allocations. */
      if (values[1].heap != source.heap) {
        memcpy(values[1].heap->items, source.heap->items, 239 * sizeof(ZxValue));
      }
      zx_table_set(r, values[1], zx_number(0), zx_table_get(source, zx_number(0)));
    } else {
      for (int at = 0; at < 240; at++) {
        ZxValue key = zx_number(at);
        zx_table_set(r, values[1], key, zx_table_get(source, key));
      }
    }
  }
  r->roots = roots.parent;
  return values[0];
}

/* Preserve the binary search vector at the native boundary. Sending it
   through a text string would require byte-to-text conversion for each state. */
static ZxValue restore_state(ZxRuntime *r, ZxValue self, const ZxValue *args,
                             size_t count) {
  if (count != 2 || args[0].type != ZX_TABLE ||
      args[1].heap != self.heap->items[0].heap) {
    zx_error("Shovey search restore requires its board and vector");
  }
  SearchVector *vector = zx_userdata_data(args[1], &vector_class);
  int flags = 0;
  for (int layer = 0; layer < 3; layer++) {
    ZxValue cells = zx_table_get(args[0], copy_keys[12 + layer]);
    for (int at = 0; at < 240; at++) {
      ZxValue value = zx_number(vector->bytes[layer * 240 + at]);
      if (at > 0 && cells.type == ZX_TABLE && (size_t)at <= cells.heap->length) {
        cells.heap->items[at - 1] = value;
      } else {
        zx_table_set(r, cells, zx_number(at), value);
      }
    }
  }
  for (int at = 0; at < 240; at++) {
    flags |= vector->kind_flags[vector->bytes[at]];
    if (vector->bytes[240 + at] == 40) {
      flags |= 1;
    }
  }
  static const int scalars[] = {1, 2, 4, 5};
  for (int i = 0; i < 4; i++) {
    zx_table_set(r, args[0], copy_keys[scalars[i]], zx_number(vector->bytes[720 + i]));
  }
  zx_table_set(r, args[0], copy_keys[8], zx_boolean(vector->bytes[724] & 1));
  zx_table_set(r, args[0], copy_keys[9], zx_boolean(vector->bytes[724] & 2));
  return zx_number(flags);
}

static ZxValue bind_restore(ZxRuntime *r, ZxValue self, const ZxValue *args,
                            size_t count) {
  (void)self;
  if (count != 1 || args[0].type != ZX_TABLE) {
    zx_error("Shovey search restore requires production kind flags");
  }
  SearchVector *vector = calloc(1, sizeof *vector);
  if (!vector) {
    zx_error("out of memory");
  }
  for (int kind = 0; kind < 256; kind++) {
    vector->kind_flags[kind] = (uint8_t)zx_table_get(args[0], zx_number(kind)).number;
  }
  native_vector = zx_userdata(r, &vector_class, vector, zx_void());
  return zx_native_closure(r, restore_state, &native_vector, 1);
}

ZxValue shovey_bind_distances(ZxRuntime *, ZxValue, const ZxValue *, size_t);
ZxValue shovey_bind_queries(ZxRuntime *, ZxValue, const ZxValue *, size_t);
ZxValue shovey_bind_checks(ZxRuntime *, ZxValue, const ZxValue *, size_t);

static ZxValue run(ZxRuntime *r, ZxValue self, const ZxValue *args, size_t count) {
  (void)self;
  if (count != 2 || args[0].type != ZX_TABLE || args[1].type != ZX_ARRAY) {
    zx_error("Shovey solver requires its Lua adapter and process arguments");
  }
  runtime = r;
  ZxRoots roots = {r->roots, callbacks, CALLBACK_COUNT};
  ZxRoots copy_roots = {&roots, copy_keys, 15};
  native_vector = zx_void();
  ZxRoots vector_roots = {&copy_roots, &native_vector, 1};
  boards[0] = boards[1] = zx_void();
  ZxRoots board_roots = {&vector_roots, boards, 2};
  r->roots = &board_roots;
  for (int i = 0; i < 15; i++) {
    copy_keys[i] = zx_utf8(r, copy_names[i]);
  }
  ZxValue install_copy = zx_table_get_text(r, args[0], "useCopy");
  ZxValue copy_functions[] = {zx_void(), zx_void()};
  ZxRoots function_roots = {r->roots, copy_functions, 2};
  r->roots = &function_roots;
  copy_functions[0] = zx_native_closure(r, copy_state, NULL, 0);
  copy_functions[1] = zx_native_closure(r, bind_restore, NULL, 0);
  zx_call(r, install_copy, copy_functions, 2);
  r->roots = function_roots.parent;
  ZxValue install_queries = zx_table_get_text(r, args[0], "useQueries");
  ZxValue queries = zx_native_closure(r, shovey_bind_queries, NULL, 0);
  zx_call(r, install_queries, &queries, 1);
  ZxValue install_checks = zx_table_get_text(r, args[0], "useChecks");
  ZxValue checks = zx_native_closure(r, shovey_bind_checks, NULL, 0);
  zx_call(r, install_checks, &checks, 1);
  ZxValue install_distances = zx_table_get_text(r, args[0], "useDistances");
  ZxValue distances = zx_native_closure(r, shovey_bind_distances, NULL, 0);
  zx_call(r, install_distances, &distances, 1);
  for (size_t i = 0; i < CALLBACK_COUNT; i++) {
    callbacks[i] = zx_table_get_text(r, args[0], names[i]);
    if (callbacks[i].type != ZX_FUNCTION) {
      zx_error("Shovey solver adapter has no %s", names[i]);
    }
  }
  size_t argc = args[1].heap->length;
  char **argv = calloc(argc + 1, sizeof *argv);
  if (!argv) {
    zx_error("out of memory");
  }
  for (size_t i = 0; i < argc; i++) {
    argv[i] = zx_to_utf8(r, args[1].heap->items[i]);
  }
  int status = shovey_solver_main((int)argc, argv);
  for (size_t i = 0; i < argc; i++) {
    free(argv[i]);
  }
  free(argv);
  r->roots = roots.parent;
  runtime = NULL;
  native_vector = zx_void();
  boards[0] = boards[1] = zx_void();
  memset(callbacks, 0, sizeof callbacks);
  memset(copy_keys, 0, sizeof copy_keys);
  return zx_number(status);
}

void zx_shovey_solver_register(ZxRuntime *r, void *host) {
  (void)host;
  zx_register_native(r, "shovey.solve", run);
}
