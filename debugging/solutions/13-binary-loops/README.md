# Solution — 13-binary-loops  (SPOILER)

**Symptom:** searching for 6 works (`found at index 3`). Searching for 7, which is not in the array, prints `searching for 7: ` and then never finishes. The program uses all of a CPU core and prints nothing more. (Press Ctrl-C.)

**Finding it with GDB.** Put a breakpoint at the top of the loop that prints `lo` and `hi` (`ecx` and `r9d`) and continues:

```text
break binary_search.again
commands
silent
printf "lo=%d hi=%d\n", $ecx, $r9d
continue
end
run
```

For 7 the output is `lo=0 hi=10`, `lo=0 hi=5`, `lo=2 hi=5`, `lo=3 hi=5`, `lo=3 hi=4`, and then `lo=3 hi=4` over and over. A binary search is supposed to **shrink its range on every step**, and here the range stopped changing.

**Root cause:** when `array[mid]` is smaller than the target, the code sets `lo = mid`. With `lo = 3` and `hi = 4`, the middle is `3 + (4 - 3) / 2 = 3` again. `array[3]` is 6, still smaller than 7, so `lo = 3` again, forever. The element at `mid` has just been compared and rejected, so the next range must *exclude* it: `lo = mid + 1`. (The other half, `hi = mid`, is correct because `hi` is one past the last candidate, so `mid` is already excluded.) Searching for 6 worked only because the search happened to land on `mid` and stop with `je`: the loop was wrong, but that input never exercised the wrong branch at the end.

**Fix:** `lea ecx, [rax + 1]` (`fixed.asm`). Now `hi - lo` is smaller after every step, so the loop must end: either the target is found, or the range becomes empty.

**Lesson:** for a loop, ask "what gets smaller each time?" If you cannot name it, the loop may never end. Test a search with a target that is **present**, one that is **missing**, one **smaller than everything**, and one **larger than everything**. The input that hangs is rarely the first one you try.
