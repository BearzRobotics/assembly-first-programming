# Exercise 1 — audit the interface

```console
$ nm -D --defined-only zig-out/leak_nomap/libtab.so.1.1.0 | awk '{print $3}'     # eleven names
$ nm -D --defined-only zig-out/leak_map/libtab.so.1.1.0   | awk '{print $3}'     # ten names
```

`leak_nomap` exports one name more than `include/v1_1/tab.h` declares: **`tab_debug_dump`**. The comparison is mechanical: take the exported names, remove every name the header mentions.

What proves that the version script hides it is the *other* build, `leak_map`: the source is identical (the function is still `@export`ed by the same `comptime` block), and the only difference is `lib.version_script = maps/tab-1.1.map`, whose `local: *;` line turns every symbol that is not listed under `global:` into a local symbol. `nm -D` of that library does not list the name (`check_ch23.py` counts ten names).

Why a debugging helper must not be exported under a stable soname: as soon as it is visible, some program somewhere will call it, and the maintainers can then never remove or change it without breaking that program, so a convenience that was meant to be private has become part of the ABI for the whole lifetime of the soname.
