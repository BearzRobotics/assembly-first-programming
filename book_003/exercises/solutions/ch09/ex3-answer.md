# Chapter 9, exercise 3: lazy against eager

`./zig-out/bin/gotwalk __errno_location greet greet_version`:

- At the start of `main` all three slots point into the program (the PLT stubs).
- After `greet_version()` has been called, only `greet_version` is resolved (in `libgreet.so.1`); after `greet()`, `greet` too. `__errno_location` stays a stub: nothing in the program calls it through its own PLT.

With `LD_BIND_NOW=1` all three are resolved at the start of `main`: the loader walked the whole `JMPREL` table before running the program.

A program linked with `-z now` has the tag `FLAGS` with `BIND_NOW` (and `FLAGS_1` with `NOW`) in its dynamic section; `readelf -d /usr/bin/ls` shows `FLAGS BIND_NOW` and `host` has no `FLAGS` entry. What the loader reads is the same thing the environment variable sets.
