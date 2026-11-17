# Chapter 9, independent challenge: deps

`challenge-deps.zig` reads the dynamic section itself (`PT_DYNAMIC`; `DT_STRTAB` mapped through the `PT_LOAD` that contains it) and applies the search order of `ld.so(8)` without `/etc/ld.so.cache`. The checker compiles it and compares its `NAME => PATH` answers (after `realpath`) with `ldd` for `host`, for the copy in `out/moved/bin`, and for `/usr/bin/ls`.

What skipping the cache costs: a library that is *only* in the cache (a directory listed in `/etc/ld.so.conf.d/`, such as `/usr/local/lib` on some systems) is reported as `not found` although the loader would find it. On this machine every library of the three programs is in a default directory, so the answers agree.

Note the difference in scope: `ldd` prints the whole dependency tree (for `/usr/bin/ls` it also shows `libpcre2-8.so.0`, needed by `libselinux`), `deps` only the direct dependencies of the file, like `objdump -p | grep NEEDED`. The checker compares the direct ones.
