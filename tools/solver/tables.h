/* Lua tables at the search's C boundary. Board layers and kind tables hold
   keys 1..n in the dense part, which the search reads and writes in place. */
#ifndef SHOVEY_SOLVER_TABLES_H
#define SHOVEY_SOLVER_TABLES_H
#include "../modules/lua/native.h"

static inline size_t table_span(ZxValue table) {
  return zlua_is_table(table) ? table.heap->items[1].heap->length : 0;
}

static inline ZxValue *table_cells(ZxValue table) {
  return table.heap->items[1].heap->items;
}

/* Where a key sits in a table's key span, or the span's length. A game copy keeps
   the layout of its original, so the last place of each key is tried first. */
static inline size_t table_slot(ZxValue table, ZxValue key) {
  static struct {
    const void *key;
    size_t slot;
  } last[64];

  const ZxHeap *keys = table.heap->items[2].heap;
  size_t hint = key.type == ZX_STRING ? ((uintptr_t)key.heap >> 4) % 64 : 0;
  if (key.type == ZX_STRING && last[hint].key == key.heap &&
      last[hint].slot < keys->length &&
      zx_same_value(keys->items[last[hint].slot], key)) {
    return last[hint].slot;
  }
  for (size_t i = 0; i < keys->length; i++) {
    if (zx_same_value(keys->items[i], key)) {
      if (key.type == ZX_STRING) {
        last[hint].key = key.heap;
        last[hint].slot = i;
      }
      return i;
    }
  }
  return keys->length;
}

static inline ZxValue table_get(ZxValue table, ZxValue key) {
  if (!zlua_is_table(table) || zlua_nil(key)) {
    return zx_void();
  }
  if (key.type == ZX_NUMBER && key.number >= 1 && key.number <= table_span(table) &&
      floor(key.number) == key.number) {
    return table_cells(table)[(size_t)key.number - 1];
  }
  const ZxHeap *values = table.heap->items[3].heap;
  size_t slot = table_slot(table, key);
  return slot < values->length ? values->items[slot] : zx_void();
}

static inline ZxValue table_text(ZxRuntime *r, ZxValue table, const char *name) {
  return zlua_table_get(table, zx_utf8(r, name));
}

/* Replace an existing entry in place. A new key, or a removed one, goes
   through the module, which may have to grow its key span. */
static inline void table_set(ZxRuntime *r, ZxValue table, ZxValue key, ZxValue value) {
  if (!zlua_is_table(table)) {
    zx_error("Shovey search expected a table");
  }
  if (!zlua_nil(value)) {
    if (key.type == ZX_NUMBER && key.number >= 1 && key.number <= table_span(table) &&
        floor(key.number) == key.number) {
      table_cells(table)[(size_t)key.number - 1] = value;
      return;
    }
    ZxHeap *values = table.heap->items[3].heap;
    size_t slot = table_slot(table, key);
    if (slot < values->length && !zlua_nil(values->items[slot])) {
      values->items[slot] = value;
      return;
    }
  }
  zlua_table_set(r, table, key, value);
}

/* Call a Lua rule through the module's own call entry, which follows tail calls,
   and use its first result. The search calls rules for every state it visits, so
   the entry is looked up once per runtime. */
static inline ZxValue rule_call(ZxRuntime *r, ZxValue rule, const ZxValue *args,
                                size_t count) {
  static ZxRuntime *owner;
  static ZxValue entry;
  ZxValue items[18] = {rule, zx_void()};
  if (count > 16) {
    zx_error("Shovey search passes too many arguments to a rule");
  }
  if (owner != r) {
    entry = zlua_export(r, "lua", "call");
    owner = r;
  }
  if (count) {
    memcpy(items + 2, args, count * sizeof *args);
  }
  ZxRoots roots = {r->roots, items, count + 2};
  r->roots = &roots;
  ZxValue result = zlua_first(zx_call(r, entry, items, count + 2));
  r->roots = roots.parent;
  return result;
}
#endif
