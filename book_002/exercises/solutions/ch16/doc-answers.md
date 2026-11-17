# Chapter 16, documentation exercise: `man ld.so`

1. `LD_BIND_NOW` ("since glibc 2.1.1"): "If set to a nonempty string, causes the dynamic linker to resolve all symbols at program startup instead of deferring
   function call resolution to the point when they are first referenced. This is useful when using a debugger."
2. Experiment: `python3 ldorder.py out/lazy` says `puts` is bound AFTER the loader hands control to the program; with `LD_BIND_NOW=1` in the environment
   the same command says BEFORE. (`ldorder.py` reads the loader's own `LD_DEBUG=bindings,files` log.)
3. The search order for a dependency without a slash is `DT_RPATH` (if no `DT_RUNPATH`), `LD_LIBRARY_PATH`, `DT_RUNPATH`, the cache `/etc/ld.so.cache`, the default
   directories: this is what exercise 1 tested.
4. `LD_PRELOAD` and `LD_LIBRARY_PATH` are ignored in secure-execution mode (set-user-ID programs): not run here, said from the manual.
