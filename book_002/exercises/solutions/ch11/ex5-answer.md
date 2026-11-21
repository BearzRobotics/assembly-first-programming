# Chapter 11, exercise 5 - a prototype from the code: `Curl_http_done`

**Three arguments and an integer result.** The function (`0x76390`, slot 2 of the HTTP table) begins by copying its three argument registers into callee-saved registers:

```text
   7639a:  mov  r13d, edx      argument 3, 32 bits
   763a0:  mov  ebp,  esi      argument 2, 32 bits
   763a3:  mov  rbx,  rdi      argument 1, 64 bits
```

- **argument 1, `rdi`** (copied to `rbx`): used as a base address everywhere (`lea rdi,[rbx+0x690]`, `test BYTE PTR [rbx+0x489], 1`): a pointer to a structure (the transfer).
- **argument 2, `esi`** (copied to `ebp`): 32 bits; `test ebp, ebp` asks "is it zero?" and, at the end, `mov eax, ebp` **returns it**: a *status* that the function passes through (and sometimes replaces: `mov ebp, 0x34` later is another status).
- **argument 3, `edx`** (copied to `r13d`): read as 32 bits by the copy, but the only test of it is `test r13b, r13b`: **the low byte only**, a `bool`. The callee's copy cannot say so; the later `r13b` can. That is the whole difference between *32-bit integer* and *bool* in a stripped program: **look at the width of the instruction that finally uses the value**, not the one that moved it.
- **result:** `eax` (a 32-bit value), a status.

The real prototype in `lib/protocol.h`: `CURLcode (*done)(struct Curl_easy *, CURLcode, bool)`: pointer, 32-bit, byte, and a 32-bit result. `sigguess.py` agrees on three arguments and the result and calls the third "a 32-bit integer", because it looks at the first read (the copy), not the use: **the one thing it cannot see is that the third argument is a bool.** `compare_header.py`'s method, which compares *kinds*, would call that a mismatch (byte against 32-bit); a human reading the use of `r13b` calls it a flag. `check_ch11.py` checks the three copies, the two tests and the `mov eax, ebp` in the real code.
