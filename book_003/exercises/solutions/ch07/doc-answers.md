# Chapter 7, documentation exercise: `resize` against `remap`

From the doc comments of `lib/std/mem/Allocator.zig` (Zig 0.17.1):

- `resize`: "Attempt to expand or shrink memory in place." A result of `true` means "the allocation now has the same address but a size of `new_len`"; `false` means it could not be done without moving.
- `remap`: "Attempt to expand or shrink memory, allowing relocation." A non-`null` result may be the same address or a new one; `null` means "the resize would be equivalent to allocating new memory, copying the bytes from the old memory, and then freeing the old memory", so the caller should do the copy itself.

So `remap` is the one that can move a block, and only `remap` may be implemented with something like `mremap(MREMAP_MAYMOVE)`. Both promise that the block now has `new_len` bytes; neither says anything about the bytes beyond the old length.

Experiment (`doc-resize-remap.zig`, `std.heap.page_allocator`):

```
resize 100 -> 4096 (same page): true
remap 4096 -> 1 MiB succeeded: true; first byte kept: true
a page allocation of 1 MiB has address aligned to 4096: true
```

A request for 100 bytes gets a whole page: `resize` to 4096 succeeds with the address unchanged, so all 4096 bytes were already ours. Growing to a million bytes through `remap` succeeds and the first byte survives (whether the block moved depends on the address-space layout of the run, which is why the program does not print it). I did not test `resize` past the page: whether the kernel can extend the mapping in place depends on what is mapped right behind it.
