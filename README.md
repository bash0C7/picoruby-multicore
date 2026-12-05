# picoruby-multicore

Run a computation on another core from PicoRuby, by name.

```ruby
Multicore.run(:fib, 40)   # => 102334155, computed on the second core
```

A kernel is a native function a build registers in a table. This gem hands its
arguments to the second core, waits for the result and returns it as a Ruby
value. It works on the mruby VM and the mruby/c VM, on ESP32 and RP2350.

## Installation

Add this line to your PicoRuby build configuration:

```ruby
conf.gem github: 'bash0C7/picoruby-multicore', branch: 'main'
```

A board firmware also adds `ports/<board>/multicore.c` (`esp32` or `rp2040`) to
its own source list. `examples/esp32` and `examples/rp2040` are such firmwares.

## Usage

```ruby
require 'multicore'

Multicore.run(:scale_sum, [1, 2, 3], 10)             # => 60

job = Multicore.spawn(:fib, 40)                      # returns at once
job.done?                                            # never blocks
job.value                                            # => 102334155 (waits if needed)

Multicore.open { |mc| mc.run(:dbl, [1.5, -0.25]) }   # => [3.0, -0.5]; the core is released on the way out
Multicore.close                                      # stop the worker
```

- The worker starts on the first `run` or `spawn`.
- `run` and `value` wait up to `timeout_ms` (10_000 by default; `nil` waits
  without limit), given as a trailing `{ timeout_ms: n }`. A Hash whose only key
  is `:timeout_ms` therefore cannot be the last argument. `timeout_ms` is below
  2^30.
- Spawned jobs run one after another. A job holds its slot until you collect
  it with `done?` or `value`, or drop it with `discard`.

Arguments and results are `nil`, `true`, `false`, Integer, Float, String,
Symbol, and Arrays and Hashes of those. A Symbol comes back as a Symbol where
the kernel's signature says `Symbol`, and as a String elsewhere.

### Kernels

The kernels come from a `multicore_kernels` table that a gem of the build
provides; the build fails to link without one. `include/multicore.h` defines
the table, and `examples/kernels` is a hand-written one that reads and writes
its MessagePack with `include/multicore_wire.h`.

[suppify](https://github.com/bash0C7/suppify) writes the table for a Ruby
kernel compiled by spinel. Give it this repository's `suppify/glue.rb` and a
worker, and add the gem it writes to the build:

```sh
ruby suppify.rb kernel.rb Calc.fib Calc.half -o calc --workers 1 --glue /path/to/picoruby-multicore/suppify/glue.rb
```

Each method is a kernel by its name (`Multicore.run(:fib, 40)`), with the
method's RBS type as its signature.

### Exceptions

All are under `Multicore::Error`.

| Exception | Raised when |
|---|---|
| `Multicore::CoreBusy` | the second core is in use by something else (on rp2040, `picoruby-psg` also uses core 1) |
| `Multicore::NoMemory` | the worker could not allocate its memory when it started |
| `Multicore::UnknownKernel` | the name is not in the table |
| `Multicore::QueueFull` | every job slot is taken |
| `Multicore::InputTooLarge` | the arguments do not fit the input buffer |
| `Multicore::OutputTooLarge` | the result does not fit the output buffer |
| `Multicore::TypeError` | an argument does not fit the kernel's signature, or a value cannot be sent |
| `Multicore::RangeError` | an Integer does not fit the kernel or the VM |
| `Multicore::KernelError` | the kernel raised |
| `Multicore::Timeout` | no result within `timeout_ms` |

## Build-time constants

Set them with `-D` where `ports/<board>/multicore.c` is compiled.

| Constant | Default | Meaning |
|---|---|---|
| `MULTICORE_IN_CAP` | 4096 | input buffer, bytes per job |
| `MULTICORE_OUT_CAP` | 4096 | output buffer, bytes per job |
| `MULTICORE_QUEUE_DEPTH` | 4 | job slots |
| `MULTICORE_STACK_BYTES` | 8192 | stack of the worker |

## Examples

`examples/app.rb` calls the kernels of `examples/kernels` and prints the
results; each example runs it and compares the output with
`examples/expected.txt`.

| Example | Where `app.rb` runs |
|---|---|
| `examples/posix` | PicoRuby on this machine |
| `examples/esp32` | an ESP32-S3 firmware, on QEMU |
| `examples/rp2040` | a Raspberry Pi Pico 2 W firmware, on the board |

`examples/suppify` runs its own `app.rb` against the spinel kernel
`examples/suppify/kernel.rb`, on PicoRuby for this machine and in the ESP32-S3
firmware on QEMU, and compares the output with `examples/suppify/expected.txt`;
`rake examples:suppify:posix` and `rake examples:suppify:esp32` run it on both
VMs.

`rake examples:<platform>` runs one on both VMs. The esp32 output is in
`build/esp32-<vm>/uart.log`. On a Pico 2 W, flash the `.uf2` the task prints and
read the USB serial port.

## Development

The tasks need Ruby and a C compiler, and the tests also need OpenSSL; the
32-bit tests need Linux with gcc-multilib. The suppify test and example fetch
suppify at its pinned commit and build spinel at the commit suppify pins. The
esp32 example needs ESP-IDF with its QEMU (`idf_tools.py install qemu-xtensa`,
then `. $IDF_PATH/export.sh`); the rp2040 example needs `arm-none-eabi-gcc` and
CMake.

```sh
rake -T    # the test and example tasks
```

## License

MIT
