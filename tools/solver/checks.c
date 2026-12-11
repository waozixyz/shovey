/* The fixed-board implementation of classic_deadlocks.lua. The production
   predicates build every classification table before the search starts. */
#include "zx/runtime.h"
#include <stdbool.h>
#include <stdlib.h>

enum { CELLS = 240 };

typedef struct {
  int ball[256], pit[256], paint[256];
  bool crate[256], movable[256], portal[256], walls[2][3][256];
} Classifications;

static const ZxClass classifications_class = {"Shovey deadlock classifications", free,
                                              NULL};

typedef struct {
  int ground[CELLS], objects[CELLS];
  const Classifications *kinds;
  const bool (*walls)[256];
  ZxValue crate_live;
  bool water, held[CELLS];
} Board;

static int cell(ZxValue table, int at) {
  if (at > 0 && table.type == ZX_TABLE && (size_t)at <= table.heap->length) {
    return (int)table.heap->items[at - 1].number;
  }
  return (int)zx_table_get(table, zx_number(at)).number;
}

static bool flag(ZxValue table, int at) {
  return zx_truth(zx_table_get(table, zx_number(at)));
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

static bool trail_blocked(Board *board, const bool *trail_wall) {
  int queue[CELLS], head = 0, count = 0;
  bool live[CELLS] = {false};
  for (int at = 0; at < CELLS; at++) {
    if (board->kinds->pit[board->ground[at]] > 0 ||
        board->kinds->paint[board->ground[at]] > 0) {
      live[at] = true;
      queue[count++] = at;
    }
  }
  while (head < count) {
    int to = queue[head++];
    for (int side = 0; side < 4; side++) {
      int from = neighbor(to, side), behind = neighbor(from, side);
      if (behind < 0 || live[from]) {
        continue;
      }
      int ground = board->ground[from];
      if (!trail_wall[ground] && ground != 7 && ground != 8 && ground != 11 &&
          !board->kinds->portal[ground] && !trail_wall[board->ground[behind]]) {
        live[from] = true;
        queue[count++] = from;
      }
    }
  }
  for (int at = 0; at < CELLS; at++) {
    if (board->kinds->ball[board->objects[at]] > 0 && !live[at]) {
      return true;
    }
  }
  return false;
}

static bool frozen(Board *, int, int, bool);

static bool can_push(Board *board, int at, int axis, int from, int to, bool goal) {
  if (from < 0 || to < 0 || board->held[from] || board->held[to]) {
    return false;
  }
  const bool *walker_wall = board->walls[0];
  const bool *piece_wall = board->walls[board->objects[at] == 10 ? 0 : 1];
  if (walker_wall[board->ground[from]] || piece_wall[board->ground[to]]) {
    return false;
  }
  if (goal && !flag(board->crate_live, to)) {
    return false;
  }
  return !board->kinds->movable[board->objects[to]] ||
         !frozen(board, to, 1 - axis, false);
}

static bool frozen(Board *board, int at, int axis, bool goal) {
  int first = neighbor(at, axis), second = neighbor(at, axis + 2);
  board->held[at] = true;
  bool stuck = !can_push(board, at, axis, first, second, goal) &&
               !can_push(board, at, axis, second, first, goal);
  board->held[at] = false;
  return stuck;
}

static bool wall(Board *board, int at, int side) {
  int to = neighbor(at, side);
  return to < 0 || board->walls[0][board->ground[to]];
}

static ZxValue blocked(ZxRuntime *r, ZxValue fn, const ZxValue *args, size_t count) {
  if (count != 2) {
    zx_error("Shovey deadlocks require a board and prepared terrain");
  }
  (void)r;
  ZxValue game = args[0], map = args[1];
  Board board = {0};
  board.kinds = zx_userdata_data(fn.heap->items[0], &classifications_class);
  board.crate_live = zx_table_get(map, fn.heap->items[1]);
  board.water = zx_truth(zx_table_get(map, fn.heap->items[2]));
  board.walls = board.kinds->walls[board.water ? 1 : 0];
  ZxValue ground = zx_table_get(game, fn.heap->items[3]),
          objects = zx_table_get(game, fn.heap->items[4]);
  int powers = (int)zx_table_get(game, fn.heap->items[5]).number;
  bool current_crates = false;
  for (int at = 0; at < CELLS; at++) {
    board.ground[at] = cell(ground, at);
    board.objects[at] = cell(objects, at);
    current_crates = current_crates || board.kinds->crate[board.objects[at]];
  }
  if (powers & 1) {
    if (trail_blocked(&board, board.kinds->walls[current_crates ? 1 : 0][2])) {
      return zx_boolean(1);
    }
  }
  int balls[6] = {0}, paint[6] = {0};
  bool pits[6] = {false}, targets = false, shots = (powers & 8) != 0;
  for (int at = 0; at < CELLS; at++) {
    int object = board.objects[at], floor = board.ground[at];
    targets = targets || object == 28;
    shots = shots || floor == 26;
    int pit = board.kinds->pit[floor], painter = board.kinds->paint[floor],
        color = board.kinds->ball[object];
    if (pit > 0) {
      pits[pit - 1] = true;
    }
    if (painter > 0) {
      paint[painter - 1]++;
    }
    if (color > 0) {
      balls[color - 1]++;
      if ((wall(&board, at, 0) || wall(&board, at, 2)) &&
          (wall(&board, at, 1) || wall(&board, at, 3))) {
        return zx_boolean(1);
      }
    } else if (board.crate_live.type == ZX_TABLE && board.kinds->crate[object] &&
               floor != 18) {
      if (!flag(board.crate_live, at) ||
          (frozen(&board, at, 0, true) && frozen(&board, at, 1, true))) {
        return zx_boolean(1);
      }
    }
  }
  if (targets && !shots) {
    return zx_boolean(1);
  }
  int needed = 0, available = 0;
  for (int color = 0; color < 6; color++) {
    if (pits[color]) {
      available += paint[color];
    } else {
      needed += balls[color];
    }
  }
  return zx_boolean(needed > available);
}

ZxValue shovey_bind_checks(ZxRuntime *r, ZxValue self, const ZxValue *args,
                           size_t count) {
  (void)self;
  if (count != 1 || args[0].type != ZX_TABLE) {
    zx_error("Shovey deadlocks require production classifications");
  }
  Classifications *data = calloc(1, sizeof *data);
  if (!data) {
    zx_error("out of memory");
  }
  ZxValue balls = zx_table_get_text(r, args[0], "ball"),
          pits = zx_table_get_text(r, args[0], "pit");
  ZxValue paint = zx_table_get_text(r, args[0], "paint"),
          crates = zx_table_get_text(r, args[0], "crate");
  ZxValue movable = zx_table_get_text(r, args[0], "movable"),
          portals = zx_table_get_text(r, args[0], "portal");
  for (int kind = 0; kind < 256; kind++) {
    data->ball[kind] = cell(balls, kind);
    data->pit[kind] = cell(pits, kind);
    data->paint[kind] = cell(paint, kind);
    data->crate[kind] = flag(crates, kind);
    data->movable[kind] = flag(movable, kind);
    data->portal[kind] = flag(portals, kind);
  }
  ZxValue wall_sets = zx_table_get_text(r, args[0], "walls");
  for (int water = 0; water < 2; water++) {
    ZxValue walls = zx_table_get(wall_sets, zx_number(water));
    for (int layer = 0; layer < 3; layer++) {
      ZxValue kinds = zx_table_get(walls, zx_number(layer + 1));
      for (int kind = 0; kind < 256; kind++) {
        data->walls[water][layer][kind] = flag(kinds, kind);
      }
    }
  }
  ZxValue captures[6] = {zx_void(), zx_void(), zx_void(),
                         zx_void(), zx_void(), zx_void()};
  ZxRoots roots = {r->roots, captures, 6};
  r->roots = &roots;
  captures[0] = zx_userdata(r, &classifications_class, data, zx_void());
  static const char *const keys[] = {"crateLive", "waterMayBridge", "ground", "objects",
                                     "powers"};
  for (int key = 0; key < 5; key++) {
    captures[key + 1] = zx_utf8(r, keys[key]);
  }
  ZxValue result = zx_native_closure(r, blocked, captures, 6);
  r->roots = roots.parent;
  return result;
}
