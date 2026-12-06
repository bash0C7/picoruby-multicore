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

The kernels come from a `multicore_kernels` table; the build fails to link
without one. `include/multicore.h` defines the table. It comes from one of:

- **A Ruby kernel compiled by [spinel](https://github.com/matz/spinel)**: name
  the kernel file and its methods where the build config adds this gem.

  ```ruby
  conf.gem github: 'bash0C7/picoruby-multicore', branch: 'main' do |spec|
    spec.kernel '/path/to/kernel.rb', %w[Calc.fib Calc.half]
  end
  ```

  The kernel is a module of `def self.` methods, each typed with an inline
  `#:` RBS comment (see `examples/spinel/kernel.rb`). Each method is a kernel
  by its name (`Multicore.run(:fib, 40)`), with its RBS type as its
  signature; two modules cannot have methods of one name. The build compiles
  the kernel with spinel for its own C compiler, through
  [spinel-mrbgem](https://github.com/bash0C7/spinel-mrbgem) at the commit
  `spinel/kernel.rb` pins, and needs spinel (`SPINEL` or `PATH`) at the commit
  spinel-mrbgem pins. The worker's copy of the kernel and of spinel's runtime
  keeps only `multicore_kernels` global, so a spinel-mrbgem gem of the same
  kernel, written by spinel-mrbgem at that commit, can give the VM its own copy
  in the same build.
- **A gem written by hand**: `examples/kernels` is one; it reads and writes its
  MessagePack with `include/multicore_wire.h`.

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

`examples/spinel` runs its own `app.rb`, on PicoRuby for this machine and in
the ESP32-S3 firmware on QEMU, and compares the output with
`examples/spinel/expected.txt`. Its kernels come from `spec.kernel` over
`examples/spinel/kernel.rb`, and the VM also calls the same kernel through a
spinel-mrbgem gem. `rake examples:spinel:posix` and
`rake examples:spinel:esp32` run it on both VMs.

`rake examples:<platform>` runs one on both VMs. The esp32 output is in
`build/esp32-<vm>/uart.log`. On a Pico 2 W, flash the `.uf2` the task prints and
read the USB serial port.

## Development

The tasks need Ruby and a C compiler, and the tests also need OpenSSL; the
32-bit tests need Linux with gcc-multilib. The spinel test and example fetch
spinel-mrbgem at its pinned commit and build spinel at the commit spinel-mrbgem
pins. The esp32 example needs ESP-IDF with its QEMU
(`idf_tools.py install qemu-xtensa`, then `. $IDF_PATH/export.sh`); the rp2040
example needs `arm-none-eabi-gcc` and CMake.

```sh
rake -T    # the test and example tasks
```

## License

MIT
