# Solution — 18-heap-one-child  (SPOILER)

**Symptom:** no crash, no error, and the first answer is right. Push `9 4 7 1 8 2 6 3 5` and pop nine times. The numbers should come out `1 2 3 4 5 6 7 8 9`. They come out

```text
popped 1  popped 3  popped 4  popped 5  popped 6  popped 7  popped 8  popped 2  popped 9
```

The `2` is not first among what is left after the `1`, and it appears next to last. Fewer than nine pushes often work: with three numbers there is never a node with two children that both matter, so a short test passes and the bug waits for a bigger one.

**Look at the array, not the output.** `p` prints the heap. After the pushes (correct) and after one pop:

```text
after the pushes:   1 3 2 4 8 7 6 9 5       the heap rule holds: 1 <= 3, 2;  3 <= 4, 8;  2 <= 7, 6;  4 <= 9, 5
after one pop:      3 4 2 5 8 7 6 9         3 is the root, and its right child 2 is SMALLER than it
```

The heap rule says every element is at most both of its children. After the pop, the root `3` is larger than its right child `2`. That is the whole bug: the rule is broken, and the next pop trusts it. (The other things to check, in this order: are the pushes right? Yes, the array after them obeys the rule. Is the pop's first step right? Yes, `1` came out. So the damage is in the repair that follows: the sift-down.)

**Root cause:** `pop_value` moves the last element (`5`) to the root and sinks it. A sinking element must be compared with the **smaller of its two children** and swapped with that one. `broken.asm` looks only at the **left** child (`2*i + 1`) and follows it every time. Here the root's children are `3` and `2`: the `5` is compared with `3`, the `3` moves up, and the right child `2` is never looked at. The pushes cannot have this bug: an element moving up has exactly one parent, so there is nothing to choose between.

**How to see it in the debugger.** Stop in `pop_value` and step through the sift-down with `si`, printing the register that holds the child's index after each step (LLDB: `breakpoint set -n pop_value`, `run < FILE`, `si`, `register read r8`; GDB: `break pop_value`, `stepi`, `p $r8`) and the array with `x/9dw &heap`. You will see that `r8d`, the child being compared, is always `2*ecx + 1`: an odd index, the left child, and never an even one.

**Fix** (`fixed.asm`): before comparing with the child, pick the smaller of the two children, when there are two:

```asm
    lea   r10d, [r8 + 1]            # the right child
    cmp   r10d, eax
    jae   .Lone_child               # there is no right child
    cmp   [rsi + r10*4], r9d
    jae   .Lone_child               # the right child is not smaller than the left one
    mov   r8d, r10d                 # the right child is the smaller: follow it
    mov   r9d, [rsi + r8*4]
.Lone_child:
```

Then pop the same nine numbers: `1 2 3 4 5 6 7 8 9`, and the array after one pop is `2 3 5 4 8 7 6 9`. The library's `pq_sift_down` (Chapter 18) has this logic, and its tests compare it with a Python model on thousands of random sequences, with a control that plants this exact bug and must fail.

**Lesson:** a structure with an *invariant* (here the heap rule) can be wrong for many operations and still give the right first answer. Check the invariant itself, after every operation, instead of waiting for the output to look wrong. That is the idea of the debug build in Chapter 22: a function that walks the whole structure and tests the rule. For a heap it is three lines: for every `i > 0`, `heap[(i-1)/2] <= heap[i]`.
