# Chapter 14, exercise 2: what does the loader need? (`out/elfdemo`)

From the dynamic section (`python3 elfparse.py out/elfdemo dynamic`): `NEEDED libgreet.so`, `NEEDED libc.so.6`, `RUNPATH $ORIGIN`. The loader looks first in the directory of the executable (`$ORIGIN`), then in the system's library paths (`ld.so.cache`, `/lib`, `/usr/lib`). Undefined symbols (`nm -D out/elfdemo`, the ones marked `U` or weak `w`): `greet` (from `libgreet.so`), `__printf_chk` and `__libc_start_main` (libc), and the weak `__cxa_finalize`, `__gmon_start__`, `_ITM_registerTMCloneTable`, `_ITM_deregisterTMCloneTable`.

The experiment (the checker does it in a temporary directory, with a copy of the program and no library, so nothing in `out/` is moved):

    error while loading shared libraries: libgreet.so: cannot open shared object file: No such file or directory

The name printed, `libgreet.so`, is the string of the `NEEDED` entry: it lives in `.dynstr` and the `NEEDED` record gives its offset. The message comes from the loader, before any of the program's code runs.
