#include <stddef.h>
#include <stdint.h>

#include "pico/stdlib.h"

void example_run_app(uint8_t *heap, size_t heap_size);

static uint8_t heap[256 * 1024] __attribute__((aligned(8)));

int
main(void)
{
  example_run_app(heap, sizeof(heap));
  while (true) {
    tight_loop_contents();
  }
}
