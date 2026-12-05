#include <stddef.h>
#include <stdint.h>

void example_run_app(uint8_t *heap, size_t heap_size);

static uint8_t heap[172 * 1024] __attribute__((aligned(8)));

void
app_main(void)
{
  example_run_app(heap, sizeof(heap));
}
