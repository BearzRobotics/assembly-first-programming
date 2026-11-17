# Exercise 4: reading the filter

`rload --dump-policy` prints the 14 instructions. Followed by hand (the accumulator holds the last loaded word; a jump skips
`jt` or `jf` instructions after the next one):

| system call | decision | why |
|---|---|---|
| `read(0, ...)` | allow | instruction 3 jumps to the final `RET ALLOW` |
| `write(1, ...)` | allow | instruction 7 sends `write` to the descriptor check; the argument is 1: instruction 10 allows |
| `write(2, ...)` | allow | the argument is 2: instruction 11 allows |
| `write(5, ...)` | kill | the argument is neither: instruction 12 returns `RET KILL_PROCESS` |
| `getpid()` | kill | no instruction mentions it: falls to instruction 8 |
| `exit_group(0)` | allow | instruction 6 |
| anything from another architecture's convention | kill | instruction 1 compares the architecture field before the number is looked at |

The last row matters: a 32-bit program calling through `int 0x80` has system-call numbers that mean different calls (number 4 is
`write` there and `stat` here); without the architecture check a number-based allow-list would be wrong for such calls.

```values
read = allow
write_1 = allow
write_2 = allow
write_5 = kill
getpid = kill
exit_group = allow
other_arch = kill
```
