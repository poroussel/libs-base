/* Helpers for the harnesses which take their input as a sequence of
 * operations: a reader which gives zeros at the end of the input, and
 * CHECK() which aborts (so that the input is saved) when a result differs
 * from that of a simple model.
 */
#include "fuzz_common.h"
#include <stdio.h>
#include <stdlib.h>

typedef struct { const uint8_t *p; size_t n; } Ops;

static inline unsigned
op8(Ops *o)
{
  if (o->n == 0) return 0;
  o->n--;
  return *o->p++;
}
static inline unsigned
op16(Ops *o)
{
  unsigned	h = op8(o);

  return (h << 8) | op8(o);
}
/* A range within length. */
static inline NSRange
opRange(Ops *o, NSUInteger length)
{
  NSUInteger	loc = op8(o) % (length + 1);

  return NSMakeRange(loc, op8(o) % (length - loc + 1));
}
#define	CHECK(X, ...) do { if (!(X)) { \
  fprintf(stderr, "CHECK failed line %d: %s: ", __LINE__, #X); \
  fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); abort(); } } while (0)
