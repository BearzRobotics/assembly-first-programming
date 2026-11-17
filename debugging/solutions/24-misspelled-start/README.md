# Solution — 24-misspelled-start  (SPOILER)

**Symptom:** the build "succeeds" (`make` exits 0), the program prints `Hello!`, and then crashes with `Segmentation fault` (exit status 139) instead of exiting with status 5. The only hint is one line during the build that is easy to miss:

```text
ld: warning: cannot find entry symbol _start; defaulting to 0000000000401000
```

**Root cause:** the file exports `start`, but the linker looks for the symbol **`_start`** by default. When it cannot find it, it only *warns* and uses the address of the start of `.text` as the entry point. Here that address (`0x401000`) is the function `helper`, which was written first. So the program began by running `helper` as if it were the main program: it printed `Hello!` (by luck, `helper` does something plausible) and then executed `ret`. But nobody had `call`ed `helper`, so `ret` popped whatever was on the stack: at program start that is `argc` (the number 1). The CPU jumped to address `0x1` and crashed. In GDB: `Program received signal SIGSEGV` at `0x0000000000000001 in ?? ()`.

How to see it: `readelf -h broken` shows `Entry point address: 0x401000`; `nm broken` shows `helper` at `0x401000` and `start` at `0x40101c`: the entry point is not where `start` is.

**Fix:** spell it `_start` (`fixed.asm`), or tell the linker the name you chose with `ld -e start`.

**Lesson:** a warning from the linker is not noise. Treat "cannot find entry symbol" as an error. (The same crash pattern, a `ret` with nothing to return to, appeared in Chapter 9; a stack that does not hold what `ret` expects is always the cause.)
