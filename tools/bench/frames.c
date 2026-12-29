/* Times every frame of an unmodified player from outside.
 *
 * Preload this library and name a new file in SHOVEY_FRAMES. Each presented
 * frame appends one record, so a killed player keeps its samples. */
#define _GNU_SOURCE
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define TIME_ELAPSED 0x88BF
#define QUERY_RESULT_64 0x8866
enum { CAPACITY = 1 << 17, PENDING = 8 };

typedef struct {
  uint64_t start, end; /* monotonic ns around eglSwapBuffers */
  uint64_t cpu;        /* CPU ns of the drawing thread since the last swap */
  uint64_t gpu;        /* GPU ns, all ones where the driver has no timer */
} Frame;

typedef struct {
  char renderer[128];
  uint32_t count, width, height, unused;
  Frame frames[CAPACITY];
} Log;

static Log *frames;
static EGLBoolean (*swap)(EGLDisplay, EGLSurface);
static void (*query_64)(GLuint, GLenum, GLuint64 *);
static GLuint queries[PENDING];
static uint32_t owners[PENDING];
static uint64_t cpu_before;

static uint64_t now(clockid_t clock) {
  struct timespec t;
  clock_gettime(clock, &t);
  return (uint64_t)t.tv_sec * 1000000000u + (uint64_t)t.tv_nsec;
}

static void begin(void) {
  void *egl = dlopen("libEGL.so.1", RTLD_NOW);
  *(void **)&swap = egl ? dlsym(egl, "eglSwapBuffers") : NULL;
  if (!swap) {
    fprintf(stderr, "frames: cannot find eglSwapBuffers\n");
    _exit(1);
  }
  const char *path = getenv("SHOVEY_FRAMES");
  int fd = path ? open(path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0600) : -1;
  if (fd < 0 || ftruncate(fd, sizeof *frames)) {
    perror("frames: SHOVEY_FRAMES");
    _exit(1);
  }
  frames = mmap(NULL, sizeof *frames, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  close(fd);
  if (frames == MAP_FAILED) {
    perror("frames: mmap");
    _exit(1);
  }
  const char *renderer = (const char *)glGetString(GL_RENDERER);
  snprintf(frames->renderer, sizeof frames->renderer, "%s", renderer ? renderer : "");
  const char *extensions = (const char *)glGetString(GL_EXTENSIONS);
  if (extensions && strstr(extensions, "GL_EXT_disjoint_timer_query")) {
    *(void **)&query_64 = (void *)eglGetProcAddress("glGetQueryObjectui64vEXT");
  }
  if (query_64) {
    glGenQueries(PENDING, queries);
  }
}

static void collect(uint32_t slot) {
  GLuint ready = 0;
  if (!owners[slot]) {
    return;
  }
  glGetQueryObjectuiv(queries[slot], GL_QUERY_RESULT_AVAILABLE, &ready);
  if (ready) {
    GLuint64 elapsed;
    query_64(queries[slot], QUERY_RESULT_64, &elapsed);
    frames->frames[owners[slot]].gpu = elapsed;
    owners[slot] = 0;
  }
}

EGLBoolean eglSwapBuffers(EGLDisplay display, EGLSurface surface) {
  int first = !frames;
  if (first) {
    begin();
  }
  uint64_t cpu = now(CLOCK_THREAD_CPUTIME_ID);
  uint32_t at = frames->count;
  static int timing = -1;
  if (timing >= 0) {
    glEndQuery(TIME_ELAPSED);
    timing = -1;
  }
  uint64_t start = now(CLOCK_MONOTONIC);
  EGLBoolean result = swap(display, surface);
  uint64_t end = now(CLOCK_MONOTONIC);
  if (at + 1 >= CAPACITY) {
    return result;
  }
  EGLint width = 0, height = 0;
  eglQuerySurface(display, surface, EGL_WIDTH, &width);
  eglQuerySurface(display, surface, EGL_HEIGHT, &height);
  frames->width = (uint32_t)width;
  frames->height = (uint32_t)height;
  frames->frames[at].start = start;
  frames->frames[at].end = end;
  frames->frames[at].cpu = first ? 0 : cpu - cpu_before;
  if (first || !query_64) {
    frames->frames[at].gpu = UINT64_MAX;
  }
  frames->frames[at + 1].gpu = UINT64_MAX;
  __atomic_store_n(&frames->count, at + 1, __ATOMIC_RELEASE);
  if (query_64) {
    for (uint32_t i = 0; i < PENDING; i++) {
      collect(i);
    }
    uint32_t slot = (at + 1) % PENDING;
    if (!owners[slot]) {
      owners[slot] = at + 1;
      glBeginQuery(TIME_ELAPSED, queries[slot]);
      timing = (int)slot;
    }
  }
  cpu_before = now(CLOCK_THREAD_CPUTIME_ID);
  return result;
}
