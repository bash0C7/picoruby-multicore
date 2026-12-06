#include "multicore.h"
#include "multicore_wire.h"

static int32_t
read_ints(multicore_in *r, int64_t want, int64_t *args)
{
  int64_t i;
  int s;
  if (multicore_get_array(r) != want) return MULTICORE_K_MALFORMED;
  for (i = 0; i < want; i++) {
    if ((s = multicore_get_int64(r, &args[i]))) return s;
  }
  return multicore_in_done(r) ? 0 : MULTICORE_K_MALFORMED;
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
  multicore_in r = multicore_in_new(in, in_len);
  multicore_out w = multicore_out_new(out, out_cap);
  int64_t xs, i, x, k, sum = 0;
  int s;
  if (multicore_get_array(&r) != 2) return MULTICORE_K_MALFORMED;
  if ((xs = multicore_get_array(&r)) < 0) return MULTICORE_K_MALFORMED;
  for (i = 0; i < xs; i++) {
    if ((s = multicore_get_int64(&r, &x))) return s;
    sum += x;
  }
  if ((s = multicore_get_int64(&r, &k))) return s;
  multicore_put_int(&w, sum * k);
  return multicore_out_len(&w);
}

static const char *fib_signature(void) { return "(Integer) -> Integer"; }

static int32_t
fib(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  multicore_in r = multicore_in_new(in, in_len);
  multicore_out w = multicore_out_new(out, out_cap);
  int64_t n, a = 0, b = 1, t, i;
  int32_t s = read_ints(&r, 1, &n);
  if (s) return s;
  for (i = 0; i < n; i++) {
    t = (a + b) % 1000000007;
    a = b;
    b = t;
  }
  multicore_put_int(&w, a);
  return multicore_out_len(&w);
}

static const char *dbl_signature(void) { return "(Array[Float]) -> Array[Float]"; }

static int32_t
dbl(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  multicore_in r = multicore_in_new(in, in_len);
  multicore_out w = multicore_out_new(out, out_cap);
  int64_t xs, i;
  double d;
  int s;
  if (multicore_get_array(&r) != 1) return MULTICORE_K_MALFORMED;
  if ((xs = multicore_get_array(&r)) < 0) return MULTICORE_K_MALFORMED;
  multicore_put_array(&w, (uint32_t)xs);
  for (i = 0; i < xs; i++) {
    if ((s = multicore_get_float(&r, &d))) return s;
    multicore_put_float(&w, d * 2.0);
  }
  return multicore_out_len(&w);
}

static const char *parity_signature(void) { return "(Integer) -> Symbol"; }

static int32_t
parity(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  multicore_in r = multicore_in_new(in, in_len);
  multicore_out w = multicore_out_new(out, out_cap);
  int64_t n;
  int32_t s = read_ints(&r, 1, &n);
  if (s) return s;
  if (n % 2 == 0) multicore_put_str(&w, "even", 4);
  else multicore_put_str(&w, "odd", 3);
  return multicore_out_len(&w);
}

static const char *div_signature(void) { return "(Integer, Integer) -> Integer"; }

static int32_t
divide(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap)
{
  multicore_in r = multicore_in_new(in, in_len);
  multicore_out w = multicore_out_new(out, out_cap);
  int64_t args[2];
  int32_t s = read_ints(&r, 2, args);
  if (s) return s;
  if (args[1] == 0) {
    error = "divided by 0";
    return MULTICORE_K_RAISED;
  }
  multicore_put_int(&w, args[0] / args[1]);
  return multicore_out_len(&w);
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
