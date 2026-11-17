# Chapter 16, independent challenge: the stripped plugin host `plughost`

Investigation report (all facts from the stripped binary and its environment; the source `samples/plughost.c` is the answer key).

**Imports.** `nm -D out/plughost` lists `dlopen`, `dlsym` (the program loads code at run time), `getenv`, `snprintf`, `strtol`, `printf`, `fprintf`.
**Strings.** `usage: plughost NAME NUMBER`, `PLUG_DIR`, `%s/lib%s.so`, `%s_apply`, `no plugin %s`, `plugin %s has no %s`.
**Interface (hypothesis, then tested).** `plughost NAME N` builds the path `$PLUG_DIR/libNAME.so` (default `./out`), `dlopen`s it, looks up the symbol `NAME_apply`,
calls it with N and prints the integer result. `ltrace -e dlopen+dlsym` confirms both strings (`./out/libgreet.so`, `greet_apply`).
**Behavior.** `greet 5` prints 16, `shout 5` prints 25 (the two plugins in `out/` compute `3x+1` and `x*x`; found by disassembling them, `objdump -d out/libgreet.so`).
Unknown name: `no plugin foo`, exit status 1. A library without the symbol: `plugin NAME has no NAME_apply`.
**Test of the model.** A plugin written from the findings alone, `libdouble.c` (exports `double_apply`, returns `2x`), compiled with `gcc -shared -fPIC`, is accepted:
`PLUG_DIR=<its directory> ./out/plughost double 21` prints 42.
**Confidence.** High for the interface; not investigated: what happens with a plugin that has a constructor (it runs at `dlopen`, before `dlsym`: Chapter 16 §16.7).
