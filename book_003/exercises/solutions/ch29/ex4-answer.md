# Exercise 4: where was the leaked memory allocated?

`./run_fault.sh debug leak` prints a report from `std.heap.DebugAllocator` at `deinit`:

```text
error(DebugAllocator): memory address 0xADDR leaked:
fault.zig:76:28 in main
...
deinit says leak
```

The first frame under "leaked" is the allocation: `src/fault.zig` line 76, `_ = try a.alloc(u8, 100);`. The allocator records a stack trace
at every allocation and prints it when that allocation is still alive at `deinit`. Nothing in the report says where the memory *should*
have been freed; that is the reader's job. `deinit()` returns `.leak` and the program printed it. Valgrind cannot help here: Zig's allocators
use `mmap`, not `malloc`, so valgrind's leak checker has nothing to track (section 29.5).
