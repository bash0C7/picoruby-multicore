#include <string.h>

#include "multicore.h"

static int32_t
be(const uint8_t *p, int n)
{
  int32_t v = 0;
  int i;
  for (i = 0; i < n; i++) {
    v = (v << 8) | p[i];
  }
  return v;
}

static int32_t
read_array(const uint8_t *p, int32_t n, int32_t *count)
{
  if (n >= 1 && (p[0] & 0xf0) == 0x90) { *count = p[0] & 0x0f; return 1; }
  if (n >= 3 && p[0] == 0xdc) { *count = be(p + 1, 2); return 3; }
  return MULTICORE_K_MALFORMED;
}

static int32_t
read_int(const uint8_t *p, int32_t n, int64_t *v)
{
  uint64_t u = 0;
  int w, i;
  if (n < 1) return MULTICORE_K_MALFORMED;
  if (p[0] <= 0x7f) { *v = p[0]; return 1; }
  if (p[0] >= 0xe0) { *v = (int8_t)p[0]; return 1; }
  if (p[0] >= 0xcc && p[0] <= 0xcf) w = 1 << (p[0] - 0xcc);
  else if (p[0] >= 0xd0 && p[0] <= 0xd3) w = 1 << (p[0] - 0xd0);
  else return MULTICORE_K_MALFORMED;
  if (n < 1 + w) return MULTICORE_K_MALFORMED;
  for (i = 0; i < w; i++) u = (u << 8) | p[1 + i];
  if (p[0] >= 0xd0 && w < 8 && (p[1] & 0x80)) u -= (uint64_t)1 << (8 * w);
  if (p[0] == 0xcf && (u >> 63)) return MULTICORE_K_RANGE;
  *v = (int64_t)u;
  return 1 + w;
}

static int32_t
read_float(const uint8_t *p, int32_t n, double *d)
{
  uint64_t u = 0;
  int i;
  if (n < 9 || p[0] != 0xcb) return MULTICORE_K_MALFORMED;
  for (i = 0; i < 8; i++) u = (u << 8) | p[1 + i];
  memcpy(d, &u, sizeof *d);
  return 9;
}

static int32_t
write_int(int64_t v, uint8_t *out, int32_t cap)
{
  int i;
  if (v >= -32 && v <= 0x7f) {
    if (cap < 1) return MULTICORE_K_NOSPACE;
    out[0] = (uint8_t)v;
    return 1;
  }
  if (cap < 9) return MULTICORE_K_NOSPACE;
  out[0] = 0xd3;
  for (i = 0; i < 8; i++) out[1 + i] = (uint8_t)((uint64_t)v >> (8 * (7 - i)));
  return 9;
}

static int32_t
write_float(double d, uint8_t *out, int32_t cap)
{
  uint64_t u;
  int i;
  if (cap < 9) return MULTICORE_K_NOSPACE;
  memcpy(&u, &d, sizeof u);
  out[0] = 0xcb;
  for (i = 0; i < 8; i++) out[1 + i] = (uint8_t)(u >> (8 * (7 - i)));
  return 9;
}

static int32_t
read_args(const uint8_t *in, int32_t in_len, int32_t want, int64_t *args)
{
  int32_t count, off, n, i;
  off = read_array(in, in_len, &count);
  if (off < 0 || count != want) return MULTICORE_K_MALFORMED;
  for (i = 0; i < want; i++) {
    n = read_int(in + off, in_len - off, &args[i]);
    if (n < 0) return n;
    off += n;
  }
  return off;
}

static void noop_init(void) {}

static const char *error;

static const char *
error_message(void)
{
  return error;
}

static const char *scale_sum_signature(void) { return "(Array[Integer], Integer) -> Integer"; }

static int32_t
scale_sum(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  int32_t count, xs, off, n, i;
  int64_t x, k, sum = 0;
  off = read_array(in, in_len, &count);
  if (off < 0 || count != 2) return MULTICORE_K_MALFORMED;
  n = read_array(in + off, in_len - off, &xs);
  if (n < 0) return n;
  off += n;
  for (i = 0; i < xs; i++) {
    n = read_int(in + off, in_len - off, &x);
    if (n < 0) return n;
    off += n;
    sum += x;
  }
  n = read_int(in + off, in_len - off, &k);
  if (n < 0) return n;
  return write_int(sum * k, out, out_cap);
}

static const char *fib_signature(void) { return "(Integer) -> Integer"; }

static int32_t
fib(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  int64_t n, a = 0, b = 1, t, i;
  int32_t r = read_args(in, in_len, 1, &n);
  if (r < 0) return r;
  for (i = 0; i < n; i++) {
    t = (a + b) % 1000000007;
    a = b;
    b = t;
  }
  return write_int(a, out, out_cap);
}

static const char *dbl_signature(void) { return "(Array[Float]) -> Array[Float]"; }

static int32_t
dbl(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  int32_t count, xs, off, n, w, i;
  double d;
  off = read_array(in, in_len, &count);
  if (off < 0 || count != 1) return MULTICORE_K_MALFORMED;
  n = read_array(in + off, in_len - off, &xs);
  if (n < 0 || xs > 15) return MULTICORE_K_MALFORMED;
  off += n;
  if (out_cap < 1) return MULTICORE_K_NOSPACE;
  out[0] = (uint8_t)(0x90 | xs);
  w = 1;
  for (i = 0; i < xs; i++) {
    n = read_float(in + off, in_len - off, &d);
    if (n < 0) return n;
    off += n;
    n = write_float(d * 2.0, out + w, out_cap - w);
    if (n < 0) return n;
    w += n;
  }
  return w;
}

static const char *parity_signature(void) { return "(Integer) -> Symbol"; }

static int32_t
parity(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  int64_t n;
  const char *s;
  int32_t len, r = read_args(in, in_len, 1, &n);
  if (r < 0) return r;
  s = n % 2 == 0 ? "even" : "odd";
  len = (int32_t)strlen(s);
  if (out_cap < 1 + len) return MULTICORE_K_NOSPACE;
  out[0] = (uint8_t)(0xa0 | len);
  memcpy(out + 1, s, (size_t)len);
  return 1 + len;
}

static const char *div_signature(void) { return "(Integer, Integer) -> Integer"; }

static int32_t
divide(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  int64_t args[2];
  int32_t r = read_args(in, in_len, 2, args);
  if (r < 0) return r;
  if (args[1] == 0) {
    error = "divided by 0";
    return MULTICORE_K_RAISED;
  }
  return write_int(args[0] / args[1], out, out_cap);
}

struct mrb_state;
void mrb_multicore_example_kernels_gem_init(struct mrb_state *mrb) { (void)mrb; }
void mrb_multicore_example_kernels_gem_final(struct mrb_state *mrb) { (void)mrb; }

const multicore_kernel_t multicore_kernels[] = {
  { "scale_sum", scale_sum, scale_sum_signature, noop_init, error_message },
  { "fib", fib, fib_signature, noop_init, error_message },
  { "dbl", dbl, dbl_signature, noop_init, error_message },
  { "parity", parity, parity_signature, noop_init, error_message },
  { "div", divide, div_signature, noop_init, error_message },
  { NULL, NULL, NULL, NULL, NULL }
};
