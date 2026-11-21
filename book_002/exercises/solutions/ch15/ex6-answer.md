# Chapter 15, exercise 6: a survey script

`ex6-survey.py DIR` prints one line per ELF file in `DIR`: kind (the `kind` command of `elfparse.py`), the `NEEDED` libraries, the `RUNPATH` or `RPATH`, and whether the stack is executable (the `GNU_STACK` program header has the `X` flag). On `out/`:

    python3 ex6-survey.py ../../../chapters/15-elf-internals/out

The lines that matter (checked by `check_ch15.py`):

- `elfdemo` and `elfdemo_stripped`: `DYN interp=yes ... needed=libgreet.so,libc.so.6 rpath=$ORIGIN execstack=no`.
- `elfdemo_static`: `EXEC interp=no dynamic=no`, needed `-`, rpath `-`.
- `libgreet.so`: `DYN interp=no ... DF_1_PIE=no needed=libc.so.6`.
- `plugin` and `plugin_key`: `rpath=/opt/plug/lib`, needed `libm.so.6,libc.so.6`.
- `libgreet.o`: `REL` (an object file has no program headers, so the survey says `n/a`).

A missing `GNU_STACK` header is itself a finding: for old binaries the kernel then assumes an *executable* stack.
