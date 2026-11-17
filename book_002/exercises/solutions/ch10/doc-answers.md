# Chapter 10, documentation exercise

**In the System V AMD64 ABI** (section 3.2, *Function Calling Sequence*: the parts called *Passing of Arguments*, *Returning of Values* and the variable-argument-list material):

- A function that returns a **structure larger than 16 bytes** (classified `MEMORY`) is called with **the address of storage for the result in `rdi`, as a hidden first argument**; every real argument moves one register along (`rsi` for the first real one), and on return **`rax` holds that same address**.
- For a **call to a variadic function** `al` holds an **upper bound on the number of vector registers (`xmm0`..`xmm7`) used** by the call; the callee's prologue tests it to decide whether to spill them.
(I cite the sections by topic, not number: the ABI document was not available when this was written.)

**By experiment** (`gcc -O1 -S -masm=intel doc-sret.c`): `make` begins with `mov rax, rdi`, then stores its three results through `rdi` (`mov QWORD PTR [rdi], rsi` and so on), and returns: the hidden pointer is `rdi`, the real argument arrives in `esi`, and `rax` returns the pointer. In `main`, just before `call printf`: `mov eax, 1`: one vector register (`xmm0`, the `double`) is used. `check_ch10.py` compiles the file and checks both instructions.
