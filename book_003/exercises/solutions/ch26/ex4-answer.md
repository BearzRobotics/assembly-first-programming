# Exercise 4: allow one more call

`ex4.patch` adds `getpid` to the list: `allowed` has three entries, so the filter has `4 + 3*2 + 1 = 11` instructions instead of 9 (two more: a jump and a `ret ALLOW`). In `errno` mode `getpid()` now returns the process ID (a positive number), while `open` still returns `-1`. Apply with `patch sandbox.zig < ex4.patch`; the checker does this in a temporary copy.
