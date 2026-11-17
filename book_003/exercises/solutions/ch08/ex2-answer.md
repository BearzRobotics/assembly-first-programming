# Chapter 8, exercise 2: kernel against loader

`python3 compare.py zig-out/bin/showstack a "b c"` (run twice per line: directly, then under `eload`):

- **Same**: `argc`, every `argv[i]` (the loader passes its own `argv[1:]` on, so `argv[0]` is the program path exactly as typed), the environment (the loader forwards its own), `AT_PHENT`, `AT_PHNUM`, `AT_PAGESZ`, `AT_BASE` 0, that `AT_ENTRY` is inside the program, that `AT_RANDOM` is not all zero, that `AT_PHDR` points at the program headers, that the stack pointer was 16-byte aligned.
- **Different**: only the list of auxiliary-vector types. The kernel on this machine (7.0) gives types 27 and 28, `AT_RSEQ_FEATURE_SIZE` and `AT_RSEQ_ALIGN` (`/usr/include/linux/auxvec.h`); the loader does not copy them, because its list of forwarded entries is a fixed list written when the loader was written.
- **Might have been different and is not**: `AT_RANDOM`'s *value* and `AT_PHDR`'s *address* do differ between the two runs (different stacks, different loads), but the program prints only properties of them, not the numbers; printing the numbers would add differing lines.
