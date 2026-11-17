# Exercise 1: one library, three ways to link it

`make` builds `out/use_static` (linked with `libztimer.a`: the library's code is in the program) and `out/use_shared` (linked with
`libztimer.so`: the program records that it needs the library at run time, and where to look for it). The two print the same, line for
line. `readelf -d` shows the difference: the shared one has a `NEEDED` entry `libztimer.so.1` (the **soname**, with the major version:
the program asks for "any 1.x"), plus a `RUNPATH` of `$ORIGIN/../lib/zig-out/lib` so that it finds the library next to the build tree;
the static one has no mention of the library at all. The Zig program `consumers/zig` uses neither: it imports the library as a
**module**, compiled into the program with the other Zig code.

```values
outputs_identical = yes
shared_needed = libztimer.so.1
static_mentions_ztimer = no
runpath = $ORIGIN/../lib/zig-out/lib
```
