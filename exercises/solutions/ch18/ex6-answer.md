# Chapter 18, guided exercise 6: how deep can the recursion go?  (SPOILER)

**Question.** The recursive walk of `bst` (`r`) uses 32 bytes of stack for every level of the tree. Make the stack small with
`ulimit -s 64` (64 KiB), build a degenerate tree by inserting 1, 2, 3, ... N in order, and find by experiment the largest N for
which `r` still works. What does the arithmetic predict, and why is the measured number lower?

**Answer.** 64 KiB is 65,536 bytes, and 65,536 / 32 = 2,048 levels. The program survives about **1,900** (the exact number
varies by a hundred or more from run to run: three measurements in a row gave 1,984, 1,823 and 1,942). Past it, the program is killed
by `SIGSEGV` (exit status 139) while it walks, because a call tries to push below the end of the stack.

The measured number is lower than 2,048 for two reasons. The stack limit covers the **whole** stack, and the program's
arguments, its environment strings and the kernel's auxiliary vector were already on it when `_start` began (the kernel also
starts the stack at a randomized offset, which is why the limit moves from run to run). And `r` itself and the functions it
calls (`write_num`, the `say` macro) need stack beneath the deepest `walk`.

**The same tree, walked with the explicit stack of `tree_inorder`,** needs 4 bytes per level in a vec on the HEAP: for 3,000
levels that is 12 KB, and a heap can be as big as memory. `p` on the same tree works at any size.

**Checked:** `check_ch18.py` finds the boundary by bisection three times and requires it to lie between 1,800 and 2,047.
