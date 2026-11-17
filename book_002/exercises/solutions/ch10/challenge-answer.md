# Chapter 10, independent challenge - `challenge`

The six functions, as they were recovered. The ABI-level prototype is what the binary says; the source's is in the last column.

| address | recovered prototype | evidence | in the source |
|---|---|---|---|
| `0x401140` | `void *make_big(void *result, int n)` | `rdi` is written through (`mov [rdi],rsi`, `[rdi+8]`, `[rdi+0x10]`) and the function **begins** with `mov rax,rdi`: a **hidden result pointer**, the System V convention for a structure that does not fit in `rax:rdx`; so `esi` is the only *real* argument, and the 24 bytes written through `rdi` are the result | `struct big make_big(int n)` |
| `0x401159` | `int logf_like(const char *fmt, ...)` | the prologue **spills `rsi`, `rdx`, `rcx`, `r8`, `r9`** to the stack without otherwise reading them, then `test al, al; je` guards the spill of `xmm0`..`xmm7`: the prologue of a **variadic** function; the one argument it *does* read is `rdi` (`mov r8, rdi`: the format, passed on to `__vsnprintf_chk` as its fifth argument) | `int logf_like(const char *fmt, ...)` |
| `0x401216` | `float half(float x)` | `xmm0` read, `xmm0` written, `mulss`: single precision (`ss`, not `sd`) | `float half(float x)` |
| `0x40121f` | `int clamp(int v, int lo, int hi)` | `edi`, `esi`, `edx` compared and selected with `cmovle`/`cmovge`; callers read `eax` | `int clamp(int, int, int)` |
| `0x40122c` | `unsigned char checksum8(const unsigned char *p, size_t n)` | `rdi` a pointer (read through `[rdx]`), `rsi` a 64-bit count (`test rsi, rsi`, and `add rdi, rsi` computes the end of the array); the callers read **`al`** only | same |
| `0x401255` | `void swap_pair(struct pair *p)` | `rdi` a pointer used to load and store two 32-bit fields; nothing in `rax` before `ret`, and the caller reads no result | same |

The two traps, in the guesser's own words (`python3 sigguess.py out/challenge 0x401140:25 0x401159:189`): for `make_big` it says *two arguments, returns void*: the argument count is **off by one** (the pointer is the result) and the return is **wrong** (the result is the memory, and `rax` returns the same pointer). For `logf_like` it says **fourteen arguments**: the six spilled registers and the eight vector ones all look like reads before writes. Neither is a bug in the heuristic; both are what the rules *mean* applied to a convention that bends them, and the fix is **to know the convention's exceptions**: a function whose first act is to store into the memory `rdi` points at, and return `rdi`, returns a structure; a function that dumps all argument registers at entry is variadic. `check_ch10.py` verifies every row against the real code and the source.
