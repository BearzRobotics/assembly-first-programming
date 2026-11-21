# Chapter 19, exercise 2: which mitigations?

`DllCharacteristics`: `symdemo.exe` 0x8160, `hello_mingw.exe` 0x0160, `mystery18.exe` 0x8000.

- 0x8160 = `HIGH_ENTROPY_VA` (0x20) + `DYNAMIC_BASE` (0x40) + `NX_COMPAT` (0x100) + `TERMINAL_SERVER_AWARE` (0x8000): lld-link's defaults.
- 0x0160 is the same without `TERMINAL_SERVER_AWARE`: the MinGW linker does not set that bit.
- 0x8000 alone: only `TERMINAL_SERVER_AWARE`. No ASLR (`DYNAMIC_BASE`), no high-entropy ASLR, no `NX_COMPAT`. That is not what a linker produces by default: someone asked for `/dynamicbase:no /highentropyva:no /nxcompat:no` (the Makefile does), so the file was built to be easy to attack, or by an old or unusual toolchain, and its fixed base 0x400000 fits.

Tools: `pe_info.py --headers` and `llvm-objdump -p`. What the difference says: the bits are the *linker's* settings, so they are evidence of the toolchain and of the build options, not of what the program does.
