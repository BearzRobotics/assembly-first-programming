# Appendix H — x86-64 Architecture Reference (for systems code)

The processor state and instructions that kernels, bootloaders and drivers touch and ordinary application code never does: modes, control registers, flags, descriptor formats, MSRs and the system instructions. Application-level instructions are in Book 2's [Appendix C](../../book_002/appendices/C-x86-64-instruction-reference.md) and Book 1. Official source: the *Intel 64 and IA-32 Architectures Software Developer's Manual* ([intel-sdm.pdf](../../reference/manuals/vendor/intel-sdm.pdf)): Volume 2 (instruction set), Volume 3 (system programming: chapters 2–6 for the material below). Encodings and descriptor bytes in this appendix were produced by programs (`llvm-mc`, `samples/descriptors.py`) and are re-checked by `make test`; the bit tables are *from the manual, not re-run* except where a chapter exercises them under QEMU (named in the text). Teaching chapters: [Chapter 16](../chapters/16-understanding-the-boot-process/README.md) (modes at boot), [Chapter 17](../chapters/17-building-a-bootloader/README.md) (the switch to long mode), [Chapter 18](../chapters/18-interrupts-and-exceptions/README.md) (GDT, IDT, exceptions).

<!-- diagrams: 1 -->

## H.1 Modes and the road to long mode

```text
 reset ─▶ real mode (16-bit, 1 MiB, segment*16+offset) ─▶ set CR0.PE ─▶ protected mode (32-bit, GDT)
        ─▶ set CR4.PAE, load CR3 (page tables), set EFER.LME (MSR 0xC0000080), set CR0.PG
        ─▶ long mode (compatibility sub-mode) ─▶ far jump to a code segment with L=1 ─▶ 64-bit mode
```

At reset `CS = 0xF000` and `RIP = 0xFFF0` (the reset vector): the QEMU gdb stub shows this on the machine of the samples:

<!-- run: samples/qemugdb.sh -->
```text
cs=0xf000 rip=0xfff0
```

## H.2 Control registers and flags (from the SDM, Vol. 3, 2.5 and 3.4.3)

| Register / bit | Meaning |
|---|---|
| `CR0.PE` (bit 0), `PG` (31), `WP` (16) | protected mode on, paging on, honour read-only pages in ring 0 |
| `CR2` | faulting linear address after a page fault |
| `CR3` | physical address of the top-level page table (PML4) |
| `CR4.PAE` (5), `PGE` (7), `OSFXSR` (9), `OSXSAVE` (18) | PAE paging (required for long mode), global pages, SSE state enabled |
| `EFER` (MSR `0xC0000080`) `SCE`, `LME`, `LMA`, `NXE` | `syscall` enable, long-mode enable/active, no-execute |
| `RFLAGS` `CF PF AF ZF SF` = bits 0, 2, 4, 6, 7; `TF` 8; `IF` 9; `DF` 10; `OF` 11; `IOPL` 12–13 | status flags, trap, interrupt-enable, direction, overflow, I/O privilege |

SSE is **off** at reset (CR4.OSFXSR clear): the first Zig guest of [Chapter 19](../chapters/19-communicating-with-hardware/README.md) died on an SSE instruction for exactly that reason; freestanding Zig is built with the SSE features removed (see [Appendix B](B-zig-systems-programming-reference.md)).

## H.3 Descriptors, built by hand

Segments and gates are packed bit fields; the program encodes the common ones with the field positions of the manual:

<!-- run: python3 -I samples/descriptors.py -->
```text
null        0000000000000000
code64 ring0 00af9a000000ffff   access 0x9a (P, DPL0, S, code, R), flags 0xa (G, L)
data   ring0 00cf92000000ffff   access 0x92 (P, DPL0, S, data, W), flags 0xc (G, D/B)
code64 ring3 00affa000000ffff   access 0xfa (DPL3)
interrupt gate (handler 0xffffffff80001234, selector 0x08, type 0xe): 80008e0000081234 00000000ffffffff
bytes: 34 12 08 00 00 8e 00 80 ff ff ff ff 00 00 00 00
trap gate type is 0xf; the IDT has 256 entries of 16 bytes = 4096 bytes; lidt limit = 4095
```

The `0x00af9a000000ffff` form is the flat 64-bit code segment (L=1, D=0): base and limit are ignored in 64-bit mode, which is why long-mode kernels use the same values everywhere. A gate holds the handler address in three pieces (bits 0–15, 48–63 of the low word and the whole high word); the `type` field distinguishes an interrupt gate (`0xe`, clears IF) from a trap gate (`0xf`). `lgdt`/`lidt` take a 10-byte pseudo-descriptor (16-bit limit, 64-bit base): a `packed struct(u80)` in Zig ([Chapter 18](../chapters/18-interrupts-and-exceptions/README.md)).

## H.4 System instructions (encodings from `llvm-mc`)

<!-- run: samples/encodings.sh -->
```text
syscall        | 0f 05
sysretq        | 48 0f 07
cli            | fa
sti            | fb
hlt            | f4
iretq          | 48 cf
cpuid          | 0f a2
rdmsr          | 0f 32
wrmsr          | 0f 30
lgdt [rax]     | 0f 01 10
lidt [rax]     | 0f 01 18
ltr ax         | 0f 00 d8
swapgs         | 0f 01 f8
out dx, al     | ee
in al, dx      | ec
mov cr3, rax   | 0f 22 d8
invlpg [rax]   | 0f 01 38
lfence         | 0f ae e8
mfence         | 0f ae f0
pause          | f3 90
int3           | cc
ud2            | 0f 0b
```

| Instruction | Use |
|---|---|
| `syscall` / `sysretq` | fast kernel entry / exit; target in `LSTAR` (MSR `0xC0000082`) |
| `cli` `sti` `hlt` | mask interrupts, unmask, halt until one arrives |
| `lgdt` `lidt` `ltr` | load the GDT, IDT and task register |
| `rdmsr` `wrmsr` | MSR in `ecx`, value in `edx:eax`; privileged |
| `in` `out` | port I/O ([Appendix J](J-hardware-interface-reference.md)) |
| `invlpg`, `mov cr3` | invalidate a TLB entry / switch address space |
| `swapgs` | swap `GS` base with `KernelGSbase` on entry from user mode |
| `lfence` `mfence` `pause` | ordering, full fence, spin-loop hint ([Chapter 19](../chapters/19-communicating-with-hardware/README.md)) |
| `int3` `ud2` `iretq` | breakpoint, guaranteed invalid opcode, return from interrupt |

## H.5 Exceptions the book triggers

| Vector | Name | Error code? | Chapter |
|---|---|---|---|
| 0 | divide error | no | [18](../chapters/18-interrupts-and-exceptions/README.md) |
| 3 | breakpoint (`int3`) | no | 18 |
| 6 | invalid opcode (`ud2`) | no | 18 |
| 13 | general protection | yes | 18 |
| 14 | page fault (`CR2` = address) | yes | 18, [Appendix E](E-virtual-memory-reference.md) |

The table is from the SDM (Vol. 3, table 6-1) and was exercised under QEMU by the chapter's kernel. Vectors 32 and up are free for hardware interrupts (the book maps the timer there).
