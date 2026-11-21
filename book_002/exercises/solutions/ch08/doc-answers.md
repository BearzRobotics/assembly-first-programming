# Chapter 8, documentation exercise: `nm`

From `man nm` (the `nm` of GNU binutils 2.46 on this machine):

- **`U`**: the symbol is *undefined* here (the program imports it from another object, normally a shared library).
- **`T` / `t`**: the symbol is in the *text* (code) section; upper case means *global* (visible to other objects), lower case *local* (private to the object).
- **`w`**: a *weak* symbol that is not tagged as a weak object (it may stay undefined without an error: `__cxa_finalize` is one).
- **`-D`** (`--dynamic`): display the *dynamic* symbols instead of the normal symbol table. A dynamically linked program keeps the dynamic table even when stripped.

**Prediction and check.** `strip` removes the normal symbol table (`.symtab`) but not the dynamic one (`.dynsym`), which the loader needs. So `nm out/tally-stripped` prints `nm: out/tally-stripped: no symbols`, and `nm -D out/tally-stripped` prints the imports as `U` lines with their library version, for example `U fgets@GLIBC_2.2.5`, and the weak `w __cxa_finalize@GLIBC_2.2.5`. That is exactly the table `imports.py` reads.
