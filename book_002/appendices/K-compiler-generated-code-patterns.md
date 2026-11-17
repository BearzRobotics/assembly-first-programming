# Appendix K — Compiler-Generated Code Patterns

A catalogue of the shapes ordinary C turns into, so that you can read them back. Every listing below is real output: `gcc` 15.2.0 compiling `samples/appdemo.c` (or the small files named) with the flags in `samples/Makefile` (mostly `-O1 -fno-pie`), disassembled by `objdump -M intel` through `samples/dis.sh` (addresses and raw bytes removed), and re-checked by `make test`. The *meaning* of each pattern is the explanation next to it; the **general** claims ("compilers usually...") are from [Chapter 6](../chapters/06-recognizing-compiler-output/README.md), which compares gcc and clang at five optimization levels. Different compilers, versions and flags give different instructions for the same source: use these as a vocabulary, not as a lookup table. The instructions themselves are in [Appendix C](C-x86-64-instruction-reference.md); the argument registers are in [Appendix D](D-system-v-amd64-calling-convention.md).

## K.1 Multiplication and division by constants

`x * 5` in the source; no multiply instruction. `lea` computes `rdi + rdi*4`:

<!-- run: samples/dis.sh samples/out/appdemo mul5 -->
```text
lea    eax,[rdi+rdi*4]
ret
```

`x / 10` for an unsigned `x`; no divide instruction (a divide takes tens of cycles). The compiler multiplies by `0xcccccccd`, which is the reciprocal of ten scaled by 2^35 and rounded up, and shifts right by `0x23` (35):

<!-- run: samples/dis.sh samples/out/appdemo div10 -->
```text
mov    eax,edi
mov    edx,0xcccccccd
imul   rax,rdx
shr    rax,0x23
ret
```

The constant is checked, not assumed: `samples/magic.py` confirms that `0xcccccccd` is ceil(2^35 / 10) and that the multiply-and-shift equals the division:

<!-- run: python3 -I samples/magic.py -->
```text
0xcccccccd = ceil(2^35 / 10)
x*M >> 35 equals x // 10 for 2000012 values (edges and random): all agree
```

Any large odd-looking constant followed by `imul` and a `shr` is a division by a constant; the divisor is about 2^shift / constant. [Chapter 6](../chapters/06-recognizing-compiler-output/README.md) checks the signed versions on all 2^32 inputs.

## K.2 Branch-free selection

`x < 0 ? -x : x`: `neg` sets the sign flag; `cmovs` (move if the sign flag is set) picks the original or the negation without a jump:

<!-- run: samples/dis.sh samples/out/appdemo absval -->
```text
mov    eax,edi
neg    eax
cmovs  eax,edi
ret
```

At `-O0` the same compiler writes a compare and a branch; at `-O1` and above a short `if/else` that only picks a value becomes a `cmov`. A `cmov` in a loop is not a data-dependent branch: do not look for a conditional jump that is not there.

## K.3 Switch statements: bounds check and jump table

A `switch` over dense small values compiles to an unsigned bounds check (`cmp edi, 5` then `ja` to the default) and an indirect jump through a table in `.rodata`:

<!-- run: samples/dis.sh samples/out/appdemo classify -->
```text
cmp    edi,0x5
ja     4011b1 <classify+0x2c>
mov    edi,edi
jmp    QWORD PTR [rdi*8+0x402020]
mov    eax,0xa
ret
mov    eax,0x20
ret
mov    eax,0x2b
ret
mov    eax,0x36
ret
mov    eax,0x41
ret
mov    eax,0xffffffff
ret
mov    eax,0x15
ret
```

The table is six 8-byte code addresses at `0x402020`. Reading it in GDB shows each as a place inside `classify`:

<!-- run: gdb -q -batch -ex 'set debuginfod enabled off' -ex 'x/6a 0x402020' samples/out/appdemo 2>&1 | tail -3 | tr -s '\t ' ' ' -->
```text
0x402020: 0x401193 <classify+14> 0x4011b7 <classify+50>
0x402030: 0x401199 <classify+20> 0x40119f <classify+26>
0x402040: 0x4011a5 <classify+32> 0x4011ab <classify+38>
```

Note the order: the entries are in the order of the case values (0 to 5), but the code behind them is in whatever order the compiler laid out the blocks, and the *default* (`mov eax, 0xffffffff`) is reached by the `ja`. An index range test followed by `jmp [rdi*8+TABLE]` is the signature; the case count is the compared value plus one. Sparse switches become a chain of compares or a binary search instead. Position-independent builds store 4-byte offsets relative to the table instead of absolute addresses.

## K.4 Pointers, structures and loops

A loop that follows a pointer: `for (; n; n = n->next) s += n->key`. The `test rdi, rdi` is the `n != NULL` test, `[rdi]` is `key` (offset 0), `[rdi+8]` is `next` (offset 8); the structure layout is recovered in [Appendix L](L-common-data-structures-in-binaries.md):

<!-- run: samples/dis.sh samples/out/appdemo sum -->
```text
test   rdi,rdi
je     4011fc <sum+0x1d>
mov    eax,0x0
nop    DWORD PTR [rax+0x0]
add    eax,DWORD PTR [rdi]
mov    rdi,QWORD PTR [rdi+0x8]
test   rdi,rdi
jne    4011f0 <sum+0x11>
ret
mov    eax,0x0
ret
```

Allocation and linking: the constant `0x10` passed to `malloc` is `sizeof(struct node)`, the two stores are the two fields, and the callee-saved registers (`rbx`, `rbp`) hold arguments across the call:

<!-- run: samples/dis.sh samples/out/appdemo push -->
```text
push   rbp
push   rbx
sub    rsp,0x8
mov    rbx,rdi
mov    ebp,esi
mov    edi,0x10
call   401040 <malloc@plt>
mov    DWORD PTR [rax],ebp
mov    QWORD PTR [rax+0x8],rbx
add    rsp,0x8
pop    rbx
pop    rbp
ret
```

A growable array: the test of `len` against `cap`, the `cmove` that chooses `4` when `cap` is zero (`cap ? cap * 2 : 4`), the doubling as `lea esi, [rax+rax]`, the multiply by the element size as `shl rsi, 2`, the call to `realloc`, and the store through `data[len++]`:

<!-- run: samples/dis.sh samples/out/appdemo vec_push -->
```text
push   rbp
push   rbx
sub    rsp,0x8
mov    rbx,rdi
mov    ebp,esi
mov    eax,DWORD PTR [rdi+0xc]
cmp    DWORD PTR [rdi+0x8],eax
je     40122d <vec_push+0x2b>
mov    rdx,QWORD PTR [rbx]
mov    eax,DWORD PTR [rbx+0x8]
lea    ecx,[rax+0x1]
mov    DWORD PTR [rbx+0x8],ecx
mov    eax,eax
mov    DWORD PTR [rdx+rax*4],ebp
add    rsp,0x8
pop    rbx
pop    rbp
ret
lea    esi,[rax+rax*1]
test   eax,eax
mov    eax,0x4
cmove  esi,eax
mov    DWORD PTR [rdi+0xc],esi
mov    esi,esi
shl    rsi,0x2
mov    rdi,QWORD PTR [rdi]
call   401050 <realloc@plt>
mov    QWORD PTR [rbx],rax
jmp    401215 <vec_push+0x13>
```

## K.5 Frames, optimization levels and protections

At `-O0` every variable lives in memory and the frame pointer is used (`push rbp; mov rbp, rsp`, arguments stored at `[rbp-4]`, reloaded for each use). The same `x * 5` that was one `lea` above:

<!-- run: samples/dis.sh samples/out/appdemo-O0.o mul5 -->
```text
push   rbp
mov    rbp,rsp
mov    DWORD PTR [rbp-0x4],edi
mov    edx,DWORD PTR [rbp-0x4]
mov    eax,edx
shl    eax,0x2
add    eax,edx
pop    rbp
ret
```

The default Ubuntu build (`-fcf-protection=full`, PIE) starts every function with `endbr64`, the Control-flow Enforcement marker; otherwise the code is identical:

<!-- run: samples/dis.sh samples/out/appdemo-pie mul5 -->
```text
endbr64
lea    eax,[rdi+rdi*4]
ret
```

A **stack protector** (`-fstack-protector-strong` is the Ubuntu default) puts a random value, the canary, from `fs:0x28` between local arrays and the return address, and checks it before returning; a failed check calls `__stack_chk_fail`. Without it, the same function:

<!-- run: samples/dis.sh samples/out/canary-off.o copy_len -->
```text
push   rbx
sub    rsp,0x10
mov    rsi,rdi
mov    edx,0x10
mov    rdi,rsp
call   15 <copy_len+0x15>
  reloc R_X86_64_PLT32 strncpy-0x4
mov    rdi,rsp
call   1d <copy_len+0x1d>
  reloc R_X86_64_PLT32 strlen-0x4
add    rsp,0x10
pop    rbx
ret
```

With `-fstack-protector-all`:

<!-- run: samples/dis.sh samples/out/canary-on.o copy_len -->
```text
push   rbx
sub    rsp,0x20
mov    rsi,rdi
mov    rax,QWORD PTR fs:0x28
mov    QWORD PTR [rsp+0x18],rax
xor    eax,eax
mov    edx,0x10
mov    rdi,rsp
call   25 <copy_len+0x25>
  reloc R_X86_64_PLT32 strncpy-0x4
mov    rdi,rsp
call   2d <copy_len+0x2d>
  reloc R_X86_64_PLT32 strlen-0x4
mov    rdx,QWORD PTR [rsp+0x18]
sub    rdx,QWORD PTR fs:0x28
jne    43 <copy_len+0x43>
add    rsp,0x20
pop    rbx
ret
call   48 <copy_len+0x48>
  reloc R_X86_64_PLT32 __stack_chk_fail-0x4
```

The three lines that load `fs:0x28`, store it at `[rsp+0x18]`, and later compare and `jne` to a call of `__stack_chk_fail` are the protector; ignore them when recovering what the function *does*. (The `call` instructions here show relocation placeholders because the file is an object that was never linked.)

## K.6 Names the compiler invents

A symbol such as `foo.constprop.0`, `foo.isra.0`, `foo.part.0` or `foo.cold` is a compiler-made variant of `foo` (constant propagation, argument elimination, a split-out piece, a rarely-run part moved away). They appear in the symbol table of an unstripped optimized binary; [Chapter 6](../chapters/06-recognizing-compiler-output/README.md) names them from the GCC manual and found `.constprop.0` in practice (the others are from the manual, not reproduced). Small functions may disappear entirely (inlined), merge (identical code folding in some linkers), or become a jump instead of a call and a return (a *tail call*, at `-O2`).

## K.7 A reading checklist

1. Identify the compiler and the flags first ([Chapter 3](../chapters/03-identifying-an-executable/README.md): the `.comment` section, `endbr64`, the presence of a canary).
2. Skip the prologue and epilogue; note which callee-saved registers are saved: they are the function's long-lived variables.
3. Name each constant: a size passed to an allocator, a table address, a magic divisor.
4. Name each memory access by its shape: `[reg+8]` a field, `[base+index*4]` an `int` array, `[base+index*8]` a pointer array or a jump table.
5. Only then ask what the whole function computes, and write it down as C.
