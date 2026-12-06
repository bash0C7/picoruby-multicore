#ifndef PICORUBY_MULTICORE_WIRE_H_
#define PICORUBY_MULTICORE_WIRE_H_

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "multicore.h"

typedef struct { const uint8_t *p, *end; } multicore_in;
typedef struct { uint8_t *start, *p, *end; bool full; } multicore_out;

static inline multicore_in
multicore_in_new(const uint8_t *in, int32_t len)
{
  multicore_in r = { in, in + len };
  return r;
}

static inline multicore_out
multicore_out_new(uint8_t *out, int32_t cap)
{
  multicore_out w = { out, out, out + cap, false };
  return w;
}

static inline bool
multicore_in_done(const multicore_in *r)
{
  return r->p == r->end;
}

static inline int32_t
multicore_out_len(const multicore_out *w)
{
  return w->full ? MULTICORE_K_NOSPACE : (int32_t)(w->p - w->start);
}

static inline bool
multicore_take(multicore_in *r, size_t n, const uint8_t **at)
{
  if ((size_t)(r->end - r->p) < n) return false;
  *at = r->p;
  r->p += n;
  return true;
}

static inline bool
multicore_take_be(multicore_in *r, size_t n, uint64_t *v)
{
  const uint8_t *b;
  size_t i;
  if (!multicore_take(r, n, &b)) return false;
  *v = 0;
  for (i = 0; i < n; i++) *v = (*v << 8) | b[i];
  return true;
}

static inline int64_t
multicore_get_array(multicore_in *r)
{
  uint64_t v;
  const uint8_t *t;
  if (!multicore_take(r, 1, &t)) return -1;
  if ((*t & 0xf0) == 0x90) return *t & 0x0f;
  if (*t == 0xdc) return multicore_take_be(r, 2, &v) ? (int64_t)v : -1;
  if (*t == 0xdd) return multicore_take_be(r, 4, &v) ? (int64_t)v : -1;
  return -1;
}

static inline int
multicore_get_int64(multicore_in *r, int64_t *out)
{
  uint64_t v;
  const uint8_t *t;
  if (!multicore_take(r, 1, &t)) return MULTICORE_K_MALFORMED;
  if (*t <= 0x7f) { *out = *t; return 0; }
  if (*t >= 0xe0) { *out = (int8_t)*t; return 0; }
  switch (*t) {
    case 0xcc: if (!multicore_take_be(r, 1, &v)) break; *out = (int64_t)v; return 0;
    case 0xcd: if (!multicore_take_be(r, 2, &v)) break; *out = (int64_t)v; return 0;
    case 0xce: if (!multicore_take_be(r, 4, &v)) break; *out = (int64_t)v; return 0;
    case 0xcf: if (!multicore_take_be(r, 8, &v)) break; if (v > INT64_MAX) return MULTICORE_K_RANGE; *out = (int64_t)v; return 0;
    case 0xd0: if (!multicore_take_be(r, 1, &v)) break; *out = (int8_t)v; return 0;
    case 0xd1: if (!multicore_take_be(r, 2, &v)) break; *out = (int16_t)v; return 0;
    case 0xd2: if (!multicore_take_be(r, 4, &v)) break; *out = (int32_t)v; return 0;
    case 0xd3: if (!multicore_take_be(r, 8, &v)) break; *out = (int64_t)v; return 0;
  }
  return MULTICORE_K_MALFORMED;
}

static inline int
multicore_get_int(multicore_in *r, intptr_t *out)
{
  int64_t v;
  int s = multicore_get_int64(r, &v);
  if (s) return s;
  if (v < INTPTR_MIN || v > INTPTR_MAX) return MULTICORE_K_RANGE;
  *out = (intptr_t)v;
  return 0;
}

static inline int
multicore_get_float(multicore_in *r, double *out)
{
  uint64_t v;
  int64_t i;
  int s;
  if (r->p < r->end && *r->p == 0xcb) {
    r->p++;
    if (!multicore_take_be(r, 8, &v)) return MULTICORE_K_MALFORMED;
    memcpy(out, &v, 8);
    return 0;
  }
  if (r->p < r->end && *r->p == 0xca) {
    uint32_t w;
    float f;
    r->p++;
    if (!multicore_take_be(r, 4, &v)) return MULTICORE_K_MALFORMED;
    w = (uint32_t)v;
    memcpy(&f, &w, 4);
    *out = f;
    return 0;
  }
  s = multicore_get_int64(r, &i);
  if (s) return s;
  *out = (double)i;
  return 0;
}

static inline int
multicore_get_bool(multicore_in *r, bool *out)
{
  const uint8_t *t;
  if (!multicore_take(r, 1, &t)) return MULTICORE_K_MALFORMED;
  if (*t == 0xc3) { *out = true; return 0; }
  if (*t == 0xc2 || *t == 0xc0) { *out = false; return 0; }
  return MULTICORE_K_MALFORMED;
}

static inline int
multicore_get_str(multicore_in *r, const char **s, size_t *n)
{
  uint64_t v;
  const uint8_t *t, *b;
  if (!multicore_take(r, 1, &t)) return MULTICORE_K_MALFORMED;
  if ((*t & 0xe0) == 0xa0) v = *t & 0x1f;
  else if ((*t == 0xd9 || *t == 0xc4) && multicore_take_be(r, 1, &v)) ;
  else if ((*t == 0xda || *t == 0xc5) && multicore_take_be(r, 2, &v)) ;
  else if ((*t == 0xdb || *t == 0xc6) && multicore_take_be(r, 4, &v)) ;
  else return MULTICORE_K_MALFORMED;
  if (!multicore_take(r, (size_t)v, &b)) return MULTICORE_K_MALFORMED;
  *s = (const char *)b;
  *n = (size_t)v;
  return 0;
}

static inline void
multicore_put(multicore_out *w, const void *b, size_t n)
{
  if ((size_t)(w->end - w->p) < n) { w->full = true; return; }
  memcpy(w->p, b, n);
  w->p += n;
}

static inline void
multicore_put_be(multicore_out *w, uint8_t tag, uint64_t v, size_t n)
{
  uint8_t b[9];
  size_t i;
  b[0] = tag;
  for (i = 0; i < n; i++) b[1 + i] = (uint8_t)(v >> (8 * (n - 1 - i)));
  multicore_put(w, b, 1 + n);
}

static inline void
multicore_put_array(multicore_out *w, uint32_t n)
{
  uint8_t t;
  if (n < 16) { t = (uint8_t)(0x90 | n); multicore_put(w, &t, 1); }
  else if (n <= 0xffff) multicore_put_be(w, 0xdc, n, 2);
  else multicore_put_be(w, 0xdd, n, 4);
}

static inline void
multicore_put_int(multicore_out *w, int64_t v)
{
  uint8_t b;
  if (v >= 0 && v <= 0x7f) { b = (uint8_t)v; multicore_put(w, &b, 1); }
  else if (v < 0 && v >= -32) { b = (uint8_t)(int8_t)v; multicore_put(w, &b, 1); }
  else multicore_put_be(w, 0xd3, (uint64_t)v, 8);
}

static inline void
multicore_put_float(multicore_out *w, double d)
{
  uint64_t v;
  memcpy(&v, &d, 8);
  multicore_put_be(w, 0xcb, v, 8);
}

static inline void
multicore_put_bool(multicore_out *w, bool b)
{
  uint8_t t = b ? 0xc3 : 0xc2;
  multicore_put(w, &t, 1);
}

static inline void
multicore_put_nil(multicore_out *w)
{
  uint8_t t = 0xc0;
  multicore_put(w, &t, 1);
}

static inline void
multicore_put_str(multicore_out *w, const char *s, size_t n)
{
  uint8_t t;
  if (!s) { multicore_put_nil(w); return; }
  if (n < 32) { t = (uint8_t)(0xa0 | n); multicore_put(w, &t, 1); }
  else if (n <= 0xff) multicore_put_be(w, 0xd9, n, 1);
  else if (n <= 0xffff) multicore_put_be(w, 0xda, n, 2);
  else multicore_put_be(w, 0xdb, n, 4);
  multicore_put(w, s, n);
}

#endif
