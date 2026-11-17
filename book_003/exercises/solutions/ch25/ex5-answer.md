# Exercise 5: archive order

`ld -o x one.o libtl.a` works. `ld -o x libtl.a one.o` works too, **only because** the entry symbol `_start` is an undefined reference from the very beginning of the link: the map file says `libtl.a(rt.o) (_start)`, so `rt.o` is pulled in first, and its own reference to `zc_main` is satisfied by `one.o` later.

Change the entry to `zc_main` (`-e zc_main`) and the order starts to matter: with the archive first nothing refers to `zc_print` yet when the archive is scanned, so `rt.o` is not included, and `one.o`'s reference fails: ``undefined reference to `zc_print'``. With the archive last it links. The rule (GNU ld manual, "Command Line Options", `-l` and archives): an archive is searched once, when it appears on the command line, for symbols that are undefined at that point.
