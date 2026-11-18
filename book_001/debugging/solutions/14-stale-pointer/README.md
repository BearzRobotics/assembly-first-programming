# Solution — 14-stale-pointer  (SPOILER)

**Symptom:** the program prints three lines, then dies with `Segmentation fault` (exit status 139) on the line that raises the best score. Everything before the resize worked.

**Root cause:** `r12` holds `rbx + 4`, an **address inside the old block**. `mem_resize` allocates a new block, copies the contents, and **frees the old block** (this allocator unmaps it). The program updated `rbx` to the new address ("the board has moved"), but `r12` still points into memory that no longer exists. Writing through it faults.

In LLDB: `run` stops with `SIGSEGV: address not mapped to object (fault address=0x7ffff7ff6014)` at the line that writes through `r12`. The kernel is telling you the address is not mapped. Compare `p/x $r12` (`0x7ffff7ff6014`) with `p/x $rbx` (`0x7ffff7ff5010`, the new block): they are in different pages. GDB's `info proc mappings` at the crash lists one data page, `0x7ffff7ff5000-0x7ffff7ff6000` (where `rbx` points), and no page at `0x7ffff7ff6000`: the old block's page is gone. (In my test LLDB's `memory region $r12` printed `rwx` for that page, which contradicts both the kernel's message and GDB's list; for "is this address mapped?" trust the fault message and `/proc/PID/maps`. Appendix E §E.2 lists this among the LLDB surprises.) To run several LLDB commands after a crash, put them in a command file and use `lldb -b -s FILE`: with `-o` the commands after a signal stop are skipped.

With a different allocator (for example the C library's `malloc`/`realloc`) the old memory is not always unmapped. It may be reused for something else, and the same bug then **silently overwrites another object's data** and shows up much later, somewhere unrelated. That is far harder to find, which is why this crash is the lucky version of the bug.

**Fix:** keep the **index** (here, 1) instead of an address, and compute the address from the *current* base each time: `[rbx + r12*4]` (`fixed.asm`). An index stays valid when the block moves; an address does not.

**Lesson:** any operation that can move a block (`mem_resize`, or "append to a growing array") **invalidates every pointer into it**. Either re-derive pointers after the call, or store indexes. This is the rule behind "iterator invalidation" in C++ and the reason Rust's borrow checker refuses to let you hold a reference into a `Vec` while you push to it (Chapter 14's Transfer section shows the compiler's own message).
