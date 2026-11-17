# Chapter 14, independent challenge: the interface report for `out/plugin`

How each fact was found: `readelf -dW`, `readelf --dyn-syms -W` (or `nm -D`), `readelf -V`, `python3 elfparse.py out/plugin dynamic`, and the key `out/plugin_key` / `samples/plugin.c` for checking. `check_ch14.py` re-derives every line.

**Interface report: `libplug.so.3`**

1. **Name and dependencies.** soname `libplug.so.3` (the file is called `plugin`; the loader and the linker use the soname). Needs `libm.so.6` and `libc.so.6`, searched first in **`/opt/plug/lib`** (`RUNPATH`; an absolute path, so it is not relocatable, and the directory must exist on the target system).
2. **Exports.** Six names (four in version 1.0, two in 2.0):
   - `plug_open` `PLUG_1.0` (function), `plug_close` `PLUG_1.0` (function), `plug_run_old` `PLUG_1.0` (function), `plug_version` `PLUG_1.0` (data, an 11-byte `.rodata` object);
   - `plug_run` **`PLUG_2.0`** (function), `plug_calls` `PLUG_2.0` (data, 4 bytes in `.bss`).
   There are two version nodes, `PLUG_1.0` and `PLUG_2.0`, and `PLUG_2.0` depends on `PLUG_1.0` (`readelf -V`: "Parent 1: PLUG_1.0"). Probably history: the first release exported `plug_open`, `plug_run` and `plug_close`; version 2 changed `plug_run` (and added the counter `plug_calls`), and the old behaviour is kept as `plug_run_old`, so old callers still bind to a function that works. (In the source it is a hand-made example: `plug_run_old` is just the identity function.)
3. **Imports.** `sqrt` (`GLIBC_2.2.5`) from `libm.so.6` and `__printf_chk` (`GLIBC_2.3.4`) from `libc.so.6` (the `VERNEED` entries say which library each version belongs to), plus the usual weak references (`__gmon_start__`, `_ITM_*`, `__cxa_finalize`).
4. **Constructors and destructors.** `INIT_ARRAYSZ` is 16: **two constructors**; `FINI_ARRAYSZ` is 16: **two destructors**. One of each is the linker's (`frame_dummy` and `__do_global_dtors_aux`, present in every library); the other is the library's own. The `.init_array` slots are filled by `RELATIVE` records (`readelf -rW out/plugin | grep RELATIVE`): the addends `0x1130` and `0x11ce` are the two constructors. In the key (`nm out/plugin_key`) `0x1130` is `frame_dummy` and **`0x11ce` is `plug_load`, the library's own constructor**.
5. **`apply`**: not in the dynamic symbol table (`nm -D` does not list it, and the library has no symbol that points to code it could be reached by): it **cannot be called from outside**. `plugin_host` confirms: `dlsym(h, "apply")` returns NULL, "apply is not exported". (In the key it is `t apply`: a local symbol: the version script's `local: *;` hid it.)

`out/plugin_host ./out/plugin` prints `plug_run(16) = 8.0`, `closing after 1 calls`, `apply is not exported`: `plug_run(16)` is `sqrt(16) * 2.0`; the constructor changed the static `scale` from 1.5 to 2.0 before `plug_run` was called.
