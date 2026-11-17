# Exercise 5: the address-space limit

`hog` asks for one more MiB of heap, 512 times (it never touches the memory). With `--mem=64`, `--mem=128`, `--mem=256` and
`--mem=512` the program is refused at some point and exits with status 9; with `--mem=1024` it is never refused. 512 is not
enough because the limit counts everything the process has mapped (the program, the stack, and the loader's own mappings that the
child inherited through `fork`), not only the heap: 512 MiB of heap plus those exceeds 512 MiB.

The loader's limit is `RLIMIT_AS`: the *virtual* address space, not the memory actually used. `hog` proves it: it never touches a
page, and is stopped all the same.

```values
mem_64 = refused
mem_128 = refused
mem_256 = refused
mem_512 = refused
mem_1024 = not refused
smallest_power_of_two = 1024
```
