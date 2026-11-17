# Documentation exercise: `--gc-sections`

The GNU ld manual (`-gc-sections`, in "Command Line Options") says the linker removes sections no kept section refers to, and recommends compiling with `-ffunction-sections` and `-fdata-sections` so that each function gets a section of its own. Experiment (`doc_gc.c`, two functions, entry point `used_fn`):

| compile | link | symbols left |
|---|---|---|
| `gcc -O1 -c` | `ld --gc-sections -e used_fn` | `used_fn` and `unused_fn` (one `.text` section, all or nothing) |
| `gcc -O1 -c -ffunction-sections` | same | only `used_fn` |

So the flag matters only when the compiler hands the linker something small enough to discard. Zig does this by default for its own code (each function is a separate unit); `zc`'s output puts all functions in one `.text` section, so it would not benefit.
