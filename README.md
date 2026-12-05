# picoruby-multicore

Run a computation on another core from Ruby, by name.

You write the computation once as a kernel (a Ruby file with types, built
elsewhere into native code) and call it with `Multicore.run(:name, args...)`.
Arguments and results are ordinary Ruby values: Integer, Float, String, Symbol,
nil, true / false, and Arrays and Hashes of those, nested. The byte encoding,
the hand-over between the cores and the status codes are hidden; a failure is
an exception.

The Ruby VM stays on its own core. The kernel runs on the other one and never
touches the VM: there is no second VM instance and no interpreter over there
at all. A build compiles the kernel ahead of time with
[spinel](https://github.com/matz/spinel) into plain native code (wrapped into
a flat C ABI by [suppify](https://github.com/bash0C7/suppify)), and the other
core just calls that function directly. Writing the kernel in Ruby is for the
person, not the runtime: an ordinary Ruby method, typed once, checked against
a CRuby oracle before it ever reaches a board — not a second Ruby VM running
somewhere you can't see it.

> **Status.** The Ruby API and the C contract are settled. Checking the
> `esp32` port (M5Stack Chain DualKey) and the `rp2040` port (Raspberry Pi
> Pico 2 W) against a CRuby oracle on hardware is tracked in
> [#1](https://github.com/bash0C7/picoruby-multicore/issues/1).

## Installation

Add this line to your PicoRuby build configuration:

```ruby
conf.gem github: 'bash0C7/picoruby-multicore', branch: 'main'
# or, during local bring-up:
conf.gem gemdir: '/path/to/picoruby-multicore'
```

On `posix` this gem compiles the pthread port itself. A board port compiles with
the board SDK's include paths, so the firmware build adds
`ports/<board>/multicore.c` to its own source list (an ESP-IDF component's
`SRCS`, the CMake source list on rp2040) rather than to libmruby.
`examples/esp32` and `examples/rp2040` are such builds.

## Dependencies

[picoruby-msgpack](https://github.com/bash0C7/picoruby-msgpack), which `mrbgem.rake` pulls in. Works on
both mruby and mruby/c builds.

## Usage

```ruby
require 'multicore'

Multicore.run(:scale_sum, [1, 2, 3], 10)             # => 60

job = Multicore.spawn(:scale_sum, [1, 2, 3], 10)     # returns at once
job.done?                                            # never blocks
job.value                                            # => 60 (waits if needed)

Multicore.open { |mc| mc.run(:dbl, [1.5]) }          # => [3.0]; the core is released on the way out
Multicore.close                                      # stop the worker explicitly
```

The worker starts by itself on the first `run` or `spawn`. If something else is
using the second core, that call raises `Multicore::CoreBusy`.

### Where the kernels come from

`:scale_sum`, `:dbl` and the other names are kernels a build registers in a
table (`multicore_kernels`, see [The kernel table](#the-kernel-table)) that a gem
of the build provides. The table is generated from typed Ruby methods compiled
with spinel and wrapped with suppify, or written by hand, as `examples/kernels`
is. This gem only calls what is in the table.

**A build must provide `multicore_kernels`.** The gem has no default table. A table with only the
terminating entry makes every call raise `Multicore::UnknownKernel`. A firmware link without it fails with
`undefined reference to `multicore_kernels'` (GNU ld) or
`Undefined symbols ... "_multicore_kernels"` (Apple ld), referenced from
`mc_find_kernel` and `MULTICORE_signature` in `ports/<board>/multicore.c`. The host tests take the
table from the `test/support` gem, a hand-written set of fake kernels in `test/support/fake_kernels.c`.

### run, spawn, value

- `Multicore.run(name, *args, timeout_ms: 10_000)` calls the kernel and returns
  its result. `timeout_ms: nil` waits without limit.
- `Multicore.spawn(name, *args)` queues the call and returns a `Multicore::Job`.
  - `job.done?` is non-blocking.
  - `job.value(timeout_ms: 10_000)` and `job.wait(timeout_ms: 10_000)` wait for
    the kernel. On `Multicore::Timeout` the job goes on and can be waited for
    again.
  - `job.discard` drops a job whose result you no longer want.
- The worker is one core, so spawned jobs run one after another in the order
  they were queued. Each result belongs to its job, so you can collect them in
  any order.
- A job holds its queue slot until you collect it (`done?` or `value`). When
  every slot is taken `spawn` raises `Multicore::QueueFull`.

`run` reads `timeout_ms` from a trailing `{ timeout_ms: n }` Hash. A Hash
argument whose only key is `:timeout_ms` therefore cannot be the last argument.
A `timeout_ms` is below 2^30 (about 12 days); a larger one never expires.

## Examples

`examples/app.rb` is a PicoRuby app that uses this gem: it requires
`multicore`, calls the kernels of `examples/kernels` (a gem with a hand-written
kernel table) with `run`, `spawn` and `open`, and rescues the exceptions they
raise. Each example builds PicoRuby with this gem and those kernels for one
platform, runs `app.rb` there and compares what it prints with
`examples/expected.txt`.

| Example | Where `app.rb` runs |
|---|---|
| `examples/posix` | PicoRuby for this machine |
| `examples/esp32` | a firmware for ESP32-S3, on QEMU |
| `examples/rp2040` | a firmware for Raspberry Pi Pico 2 W, on the board |

`rake examples:<platform>` runs an example on both VMs, and
`rake examples:<platform>:<vm>` (`mruby` or `mrubyc`) on one.

A board firmware holds PicoRuby with `picoruby-machine`, this gem and the
example kernels, and `examples/board/run_app.c` starts the VM on `app.rb`
compiled into it. The QEMU output of the esp32 example is in
`build/esp32-<vm>/uart.log`. On a Pico 2 W, flash the `.uf2` the rp2040 task
prints and read the output from the USB serial port.

## Types

| Ruby | Wire | Comes back as |
|---|---|---|
| `nil`, `true`, `false` | nil, bool | the same |
| Integer | the narrowest int / uint, as the CRuby `msgpack` gem writes it | Integer |
| Float | float64 (always) | Float; a float32 reply is read too |
| String | str (raw bytes, UTF-8 or not, NUL allowed) | String |
| Symbol | str | Symbol where the kernel's return type says Symbol (see below), else String |
| Array | array | Array |
| Hash | map, in insertion order | Hash |

The wire has no Symbol, so a Symbol travels as a str. On the way back the Ruby layer reads the
**return type** of the called kernel's `signature()` (for example
`(Array[Symbol]) -> Hash[Symbol, Float]`) and turns Strings into Symbols exactly where the type says
`Symbol`: `Symbol`, `Array[Symbol]`, `Hash[Symbol, V]`, `Hash[K, Symbol]`, tuples, optionals, and nested
combinations of these. Every other String stays a String, and a signature it cannot read (or `untyped`)
leaves the result as the wire delivered it. Arguments need nothing: a Symbol argument already encodes as a str.

Anything else (a Range, your own class) raises `Multicore::TypeError` before
the worker is touched.

Floats keep every bit, including `-0.0`, infinities and subnormals, except on R2P2's mruby/c firmware
for Pico 2 W, where a subnormal Float is sent as zero
([bash0C7/picoruby-msgpack#1](https://github.com/bash0C7/picoruby-msgpack/issues/1)). Every NaN is
sent as the quiet NaN `0x7ff8000000000000`.

### Integer width

The kernel's Integer is the width spinel gives it: 8 bytes on a host, 4 bytes
on an MCU. An argument outside MessagePack's range (int64 and uint64) raises
`Multicore::RangeError` before the worker is touched. Inside it, the kernel
answers status `-4` for an Integer that does not fit its width, and that also
becomes `Multicore::RangeError`. A result the VM's Integer cannot hold raises
`Multicore::RangeError` too; on the mruby VM with `mruby-bigint` it comes back
as a Bignum instead.

## Exceptions

All are under `Multicore::Error < StandardError`. A numeric status never
reaches Ruby.

| Exception | Raised when |
|---|---|
| `Multicore::CoreBusy` | the second core is in use by something else |
| `Multicore::NoMemory` | `malloc` could not supply the job slots (or core 1's stack on rp2040) when the worker started; nothing is left allocated |
| `Multicore::UnknownKernel` | the name is not in the table (the message lists the registered names) |
| `Multicore::QueueFull` | every job slot is taken |
| `Multicore::InputTooLarge` | the encoded arguments do not fit the input buffer |
| `Multicore::OutputTooLarge` | the result does not fit the output buffer |
| `Multicore::TypeError` | an argument is not the type in the kernel's signature, or a value cannot be sent |
| `Multicore::RangeError` | an Integer does not fit MessagePack's range, the kernel's Integer width, or (in a result) the VM's Integer |
| `Multicore::KernelError` | the kernel raised; the message carries the kernel's name and the message its `error_message` returns ("the kernel raised" when the entry has none) |
| `Multicore::Timeout` | no result within `timeout_ms` (the core stopped, the heap ran out and the kernel exited, ...), or `close` while a kernel is still running |

### Limits

- `Multicore.run` reads `timeout_ms` from a trailing `{ timeout_ms: n }` Hash (mruby/c cannot tell a Hash
  argument from keywords when a method also takes `*args`). A Hash argument whose only key is
  `:timeout_ms` is therefore read as the option and cannot be the last argument.
- Every NaN is sent as the quiet NaN `0x7ff8000000000000`, and on R2P2's mruby/c firmware for Pico 2 W
  a subnormal Float is sent as zero (see Types).
- On mruby/c, picoruby-msgpack's limits apply: a String over 65535 bytes, an Array over 65535
  elements or a Hash over 32767 pairs cannot be sent or received.

## Build-time constants

Set them with `-D` where `ports/<board>/multicore.c` is compiled.

| Constant | Default | Meaning |
|---|---|---|
| `MULTICORE_IN_CAP` | 4096 | input buffer, bytes per job |
| `MULTICORE_OUT_CAP` | 4096 | output buffer, bytes per job |
| `MULTICORE_QUEUE_DEPTH` | 4 | job slots |
| `MULTICORE_STACK_BYTES` | 8192 | stack of the worker task / core 1 (rp2040: malloc'ed too) |

Nothing is reserved statically. The worker's start (the first `run` / `spawn` / `open`)
`malloc`s the job slots on the VM's core, and `close` frees them once the worker has really
stopped. A slot costs `MULTICORE_IN_CAP + MULTICORE_OUT_CAP + 28` bytes (8220 on the defaults), so the
heap holds `MULTICORE_QUEUE_DEPTH` times that while the worker runs (32,880 bytes on the defaults). On
rp2040 core 1's stack, `MULTICORE_STACK_BYTES` (8192, plus up to 8 bytes of alignment), is
`malloc`ed and freed the same way. The worker itself never allocates. When `close` cannot stop a
worker inside a long kernel within the bounded wait it raises `Multicore::Timeout` and everything
stays allocated until a later `close` (or the next start) finds the worker gone.

On esp32 the start logs (tag `multicore`) the heap headroom before it allocates, at INFO level: the
largest free block (`heap_caps_get_largest_free_block(MALLOC_CAP_8BIT)`), the free heap and the minimum
free heap ever, next to the bytes the slots and the task stack need. When the start fails for lack of
memory it logs one line at error level naming what failed (the job slots, or the task stack) with the
requested bytes and the same three figures. The posix and rp2040 ports log nothing.

`Multicore.in_cap`, `Multicore.out_cap` and `Multicore.queue_depth`
return the values a build was made with.

## Ports

| Port | Worker | Notes |
|---|---|---|
| `posix` | a pthread | compiled into libmruby; `MULTICORE_POSIX_CORE_BUSY=1` in the environment makes the start report `CoreBusy`; `MULTICORE_POSIX_FAIL_ALLOC=1` makes every allocation fail (`NoMemory`) |
| `esp32` | a FreeRTOS task pinned to core 1 | woken with a task notification |
| `rp2040` | pico-sdk core 1 | RAM resident loop and dispatch (`__not_in_flash_func`); shared-RAM state flags and `__dmb()`; `__sev()` / `__wfe()` as the doorbell |

### RP2040 notes

- Core 1 is also used by `picoruby-psg`. Only one of them can own it:
  `Multicore.run` / `Multicore.open` raise `Multicore::CoreBusy` while core 1 is
  taken.
- The hardware FIFO is not used to carry anything and none of its words reaches
  Ruby.
- The worker loop and the dispatch run from RAM. The kernel itself is ordinary
  code, so keep a kernel that must not stall on flash access short, and read the
  BOOTSEL button from core 0 only.

## The kernel table

`include/multicore.h` declares the table a build provides:

```c
typedef struct {
  const char *name;
  int32_t (*call)(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap);
  const char *(*signature)(void);
  void (*init)(void);
  const char *(*error_message)(void);
} multicore_kernel_t;
extern const multicore_kernel_t multicore_kernels[];   /* last entry: all NULL */
```

`call` takes one MessagePack array (one element per argument) and writes one
MessagePack value. It returns the bytes written, or `-1` (arguments do not fit
the signature), `-2` (output buffer too small), `-3` (the kernel raised) or `-4`
(Integer out of range). `init` runs once before that kernel's first call.

`error_message` returns the message of the exception a call that answered `-3` raised. The worker calls
it after such a call and hands the text to Ruby as the `Multicore::KernelError` message.

A gem that carries only a table takes a name without the `picoruby-` prefix (on mruby/c,
picoruby-require registers an `mrbc_<gem>_init` for a `picoruby-` gem with C sources) and defines
empty `mrb_<gem>_gem_init` and `mrb_<gem>_gem_final` (the mruby VM calls them for every gem with C
sources). `examples/kernels` and `test/support` are such gems.

## Layout

```
mrblib/multicore.rb            Multicore, Job, the signature walker, the exceptions
include/multicore.h            C contract (build constants, kernel table, submit / poll / result)
include/multicore_engine.h     job slots and the worker step, shared by every port
src/multicore.c                per-VM dispatch (src/mruby/, src/mrubyc/)
ports/posix/                   pthread worker
ports/esp32/                   FreeRTOS task on core 1
ports/rp2040/                  pico-sdk core 1
test/support/                  the gem with the hand-written table the host tests run against
test/build_config/             the PicoRuby builds the tests run on
examples/                      app.rb, its kernel table and each platform's build
.github/workflows/ci.yml       the tests and the examples on every push
```

The C side never raises: it returns a status, a String or nil, and the Ruby
layer turns that into values and exceptions, so both VMs share one Ruby layer.
The Ruby layer stays inside the mruby/c subset.

## Development

The tasks need Ruby, Rake and a C compiler, and the tests also need OpenSSL;
the 32-bit tests need Linux with gcc-multilib. The esp32 example needs ESP-IDF
with Espressif's QEMU (`idf_tools.py install qemu-xtensa`), run after
`. $IDF_PATH/export.sh`. The rp2040 example needs `arm-none-eabi-gcc`, newlib
and CMake.

```sh
rake -T    # the test and example tasks
```

The tasks fetch PicoRuby, picoruby-picotest-parallel and pico-sdk into
`build/`; `PICORUBY_DIR` and `PICOTEST_PARALLEL_DIR` name existing checkouts
instead.

## License

MIT
