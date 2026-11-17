/* A C header that Zig translates: a struct, an inline function and a libc function. */
#include <string.h>
typedef struct { int x; int y; } point;
static inline int dot(point a, point b) { return a.x * b.x + a.y * b.y; }
