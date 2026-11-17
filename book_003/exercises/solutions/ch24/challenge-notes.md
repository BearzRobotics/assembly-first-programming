# Independent challenge — a new instruction: `len`

`challenge-len.patch` is a patch for `src/vm.zig` that adds `len` (pop a list; push the number of pairs reached by following `cdr` until something that is not a pair): the opcode in `Op`, the case in `Vm.run` (with the same use-after-collect check as `car` and `cdr`) and a unit test, `len counts the pairs of a list`. The assembler needs no change: it learns opcodes from the `Op` enum by name.

`check_ch24.py` applies it to a copy of `src/vm.zig` and runs `zig test` on the copy: eight tests pass (the chapter's seven and the new one).

Two things the patch has to get right that the compiler does not check: `len` must not allocate (so it cannot trigger a collection while the list is only reachable from a local variable that was popped), and it must treat a *dead* object like `car` does, so that the collector's own bugs (section 24.8) stay visible when `len` is the first instruction to touch the object.
