#include <stdio.h>
#include <string.h>
#include "multicore.h"

static const multicore_kernel_t *
kernel(const char *name)
{
  const multicore_kernel_t *k;
  for (k = multicore_kernels; k->name; k++) {
    if (strcmp(k->name, name) == 0) return k;
  }
  return NULL;
}

static void
dump(const char *label, int32_t n, const uint8_t *out)
{
  int i;
  printf("%s %d:", label, n);
  for (i = 0; i < n; i++) printf(" %02x", out[i]);
  printf("\n");
}

static void
call(const char *label, const char *name, const uint8_t *in, int32_t in_len)
{
  uint8_t out[64];
  const multicore_kernel_t *k = kernel(name);
  int32_t r = k->call(in, in_len, out, sizeof out);
  if (r == MULTICORE_K_RAISED) printf("%s raised %d %s\n", label, r, k->error_message());
  else if (r < 0) printf("%s %d\n", label, r);
  else dump(label, r, out);
}

int
main(void)
{
  uint8_t out[64];
  const multicore_kernel_t *k;
  const uint8_t add[] = { 0x92, 0x02, 0x03 };
  const uint8_t greet[] = { 0x91, 0xa5, 'w', 'o', 'r', 'l', 'd' };
  const uint8_t half[] = { 0x91, 0x03 };
  const uint8_t half32[] = { 0x91, 0xca, 0x40, 0x40, 0x00, 0x00 };
  const uint8_t even[] = { 0x91, 0x04 };
  const uint8_t neg[] = { 0x91, 0xff };
  const uint8_t none[] = { 0x90 };
  const uint8_t blen[] = { 0x91, 0xc4, 0x04, 'a', 0, 'b', 'c' };
  const uint8_t one[] = { 0x91, 0x01 };
  const uint8_t past[] = { 0x91, 0x05 };
  const uint8_t big[] = { 0x92, 0xd3, 0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01 };
  const uint8_t huge[] = { 0x92, 0xcf, 0x80, 0, 0, 0, 0, 0, 0, 0, 0x01 };
  const uint8_t short_args[] = { 0x92, 0x02 };
  const uint8_t extra[] = { 0x92, 0x02, 0x03, 0x04 };
  const uint8_t not_array[] = { 0x02 };
  uint8_t greet16[4 + 40] = { 0x91, 0xda, 0x00, 40 };
  int32_t g;
  memset(greet16 + 4, 'a', 40);
  for (k = multicore_kernels; k->name; k++) printf("kernel %s %s\n", k->name, k->signature());
  multicore_kernels[0].init();
  call("add", "add", add, sizeof add);
  call("greet", "greet", greet, sizeof greet);
  call("half", "half", half, sizeof half);
  call("half32", "half", half32, sizeof half32);
  call("even?", "even?", even, sizeof even);
  call("check", "check", neg, sizeof neg);
  call("nully", "nully", none, sizeof none);
  call("blen", "blen", blen, sizeof blen);
  call("ignore", "ignore", one, sizeof one);
  call("slot", "slot", one, sizeof one);
  call("slot nil", "slot", past, sizeof past);
  call("count nil", "count", past, sizeof past);
  g = kernel("greet")->call(greet16, sizeof greet16, out, sizeof out);
  printf("greet16 %d: %02x %02x [%.4s]\n", g, out[0], out[1], (const char *)out + 2);
  call("big", "add", big, sizeof big);
  call("huge", "add", huge, sizeof huge);
  call("short", "add", short_args, sizeof short_args);
  call("extra", "add", extra, sizeof extra);
  call("not an array", "add", not_array, sizeof not_array);
  printf("negative %d %d\n", kernel("add")->call(add, -1, out, sizeof out), kernel("add")->call(add, sizeof add, out, -1));
  printf("nospace %d\n", kernel("greet")->call(greet, sizeof greet, out, 3));
  return 0;
}
