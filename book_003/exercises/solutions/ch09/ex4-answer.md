# Chapter 9, exercise 4: which library wins

Setup (the checker builds it in a temporary directory): `bin/host` (a copy of the program, RUNPATH `$ORIGIN/../v1`), `v1/libgreet.so.1` (the honest library), `lie/libgreet.so.1` (interface 2 under the interface-1 name).

- `LD_LIBRARY_PATH=lie bin/host`: loads **`lie/libgreet.so.1`** (the output says `interface version is 2` and `flags 0xaaaaaaaa`): `LD_LIBRARY_PATH` is searched *before* `DT_RUNPATH`. `LD_DEBUG=libs` shows `trying file=.../lie/libgreet.so.1` first and no search of the `RUNPATH` directory.
- After `patchelf --force-rpath --set-rpath '$ORIGIN/../v1' bin/host` the same directory is stored as `DT_RPATH` instead of `DT_RUNPATH`. Now the same command loads **`v1/libgreet.so.1`** (`interface version is 1`): `DT_RPATH` is searched *before* `LD_LIBRARY_PATH` when there is no `DT_RUNPATH` (`ld.so(8)`, items (1) and (2)). The environment variable can no longer redirect the program, which is why `RPATH` was the old way to pin a library and why it is deprecated: it also applied to the dependencies of the dependencies.
