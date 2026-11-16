# Solution — 20-forgot-global  (SPOILER)

**Symptom:** both files assemble without complaint, but `make` stops at the link step:

```text
ld: main.o: in function `_start':
main.asm:11:(.text+0x1): undefined reference to `print_greeting'
main.asm:12:(.text+0x6): undefined reference to `print_greeting'
```

(and one more line for `greeting_count`). Each use of a missing name is reported separately, with the source line that needed it, because the programs are assembled with `-g`.

**Root cause:** `main.o` says, with `extern`, "the name `print_greeting` is defined somewhere else". The linker looks for a definition in the other object files, but `greet.o` never *exported* the name: without `global print_greeting`, the label is **local** to `greet.asm`, which is the default. You can see this directly: `nm greet.o` shows a lowercase `t` (local code) instead of `T`, and `nm main.o` shows `U print_greeting` (undefined). A symbol must be defined **and** exported for another file to use it.

**Fix:** add `global print_greeting` (and `global greeting_count`) to `greet.asm`, as in `solutions/20-forgot-global/greet.asm`.

**Lesson:** "undefined reference" is the linker's error, not the assembler's: each file is correct by itself. Read it as "someone asked for a name that nobody exported". The two usual causes are a missing `global`, and a misspelled name (the two spellings are different symbols).
