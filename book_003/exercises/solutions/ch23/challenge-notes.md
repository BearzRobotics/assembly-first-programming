# Independent challenge — release 1.3 with `tab_clear`

Files: `challenge-1.3.patch` (a patch for `src/tab.zig`: the function, its export under `rev >= 13`, and the version string), `challenge/include/tab.h` (the 1.1 header plus `int tab_clear(tab_t *tab);`), `challenge/tab-1.3.map` (a new node `TAB_1.3 { global: tab_clear; } TAB_1.1;`) and `challenge-consumer.c`.

`check_ch23.py` applies the patch to a copy of the source, builds the library with `zig build-lib` (the same options as `build.zig`, the version script of 1.3 and the soname `libtab.so.1`), and shows:

- `abicheck.py v1_1 LIB:INCLUDE` prints `added: tab_clear (TAB_1.3)` and `verdict: compatible (new symbols: bump the minor version)`;
- the 1.0 program `out/demo` still runs against the 1.3 library (the loader is happy: it needs only `TAB_1.0`);
- `challenge-consumer.c`, compiled against the new header, prints `libtab 1.3.0: 2 entries`, `after tab_clear: 0 entries`, `after one more put: 1 entries`;
- the same program against 1.1 does not start: `version 'TAB_1.3' not found`.

The new function lives in a **new version node**, not in `TAB_1.0`: a program that uses it records that it needs `TAB_1.3`, so an old library is refused with a message instead of crashing at the first call. Why the node is named `TAB_1.3` and not `TAB_1.2`: release 1.2 added nothing (it was the broken one of the chapter), and a node is named after the release that introduced its symbols.
