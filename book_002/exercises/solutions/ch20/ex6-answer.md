# Chapter 20, exercise 6: callee-saved

`clobber` on Windows: `push rdi`, `push rsi`, `sub rsp, 0x18`, `movups [rsp], xmm6` ... restore ... `ret`: `rdi`, `rsi` and `xmm6` (in fact `xmm6` to `xmm15`) must be preserved by the callee. On Linux `clobber` is just `ret`: `rdi`, `rsi` and every `xmm` register are caller-saved there.
