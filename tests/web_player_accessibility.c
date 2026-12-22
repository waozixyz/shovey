#include "accessibility.h"
#include "host.h" /* ziran/json, a native dependency in native.json */
#include "zx/sha256.h"
#include "zx/ui/internal.h"
#include <stdlib.h>

static ZxValue text(ZxRuntime *runtime, const char *value) {
  return zx_utf8(runtime, value ? value : "");
}

static ZxValue controls(ZxRuntime *runtime, ZxValue self, const ZxValue *args,
                        size_t count) {
  (void)self;
  (void)args;
  (void)count;
  if (a11y_build(zx_ui.bundle) < 0) {
    return text(runtime, "[]");
  }
  const char *names[] = {"id", "name", "value", "role", "x", "y", "w", "h", "disabled"};
  ZxValue values[9], keys[9];
  ZxValue persistent[3] = {zx_void(), zx_void(), zx_void()};
  for (size_t index = 0; index < sizeof keys / sizeof keys[0]; ++index) {
    keys[index] = zx_void();
    values[index] = zx_void();
  }
  ZxRoots roots = {runtime->roots, persistent, 3};
  ZxRoots keyRoots = {&roots, keys, 9};
  ZxRoots valueRoots = {&keyRoots, values, 9};
  runtime->roots = &valueRoots;
  persistent[0] = zx_array(runtime, NULL, 0);
  persistent[1] = text(runtime, "push");
  for (size_t index = 0; index < sizeof keys / sizeof keys[0]; ++index) {
    keys[index] = text(runtime, names[index]);
  }
  for (int index = 0; index < a11y_count(); ++index) {
    const A11yNode *node = a11y_node(index);
    if ((!node->id_attr || !*node->id_attr) && (!node->name || !*node->name)) {
      continue;
    }
    values[0] = text(runtime, node->id_attr);
    values[1] = text(runtime, node->name);
    values[2] = text(runtime, node->value);
    values[3] = text(runtime, node->role);
    values[4] = zx_number(node->x);
    values[5] = zx_number(node->y);
    values[6] = zx_number(node->w);
    values[7] = zx_number(node->h);
    values[8] = zx_boolean((node->flags & A11Y_DISABLED) != 0);
    persistent[2] = zx_object(runtime, keys, values, sizeof keys / sizeof keys[0]);
    zx_method(runtime, persistent[0], persistent[1], &persistent[2], 1);
  }
  ZiranJsonHostResult result = ziran_json_host_write(runtime, persistent[0]);
  runtime->roots = roots.parent;
  if (result.error) {
    zx_error("cannot encode accessibility controls: %s", result.error);
  }
  return result.value;
}

static ZxValue sha256(ZxRuntime *runtime, ZxValue self, const ZxValue *args,
                      size_t count) {
  (void)self;
  size_t size;
  char *bytes = zx_check_string(runtime, args, count, 0, &size, "sha256");
  char digest[65];
  zx_sha256_hex(bytes, size, digest);
  free(bytes);
  return text(runtime, digest);
}

void zx_shovey_test_register(ZxRuntime *runtime, void *host) {
  (void)host;
  zx_register_native(runtime, "tests.profileControls", controls);
  zx_register_native(runtime, "tests.sha256", sha256);
}
