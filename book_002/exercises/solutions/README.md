# Exercise solutions for Book 2 (SPOILERS)

Try the investigations first. Every answer here was produced by running the commands it quotes against the chapter's own samples, and each chapter's `check_chNN.py` re-derives the answers from the samples (run it from this directory, after `make` in the chapter). The samples, their sources and their exact build flags are in the chapter directories.

| Exercise | Result |
|---|---|
| ch01 ex1 | `file`: 64-bit x86-64 ELF, dynamically linked, not stripped; `strings` (73 lines) shows the usage line, `open-sesame`, both door messages, `puts`, `strcmp`; three questions each tied to a tool ([`ex1-answer.md`](ch01/ex1-answer.md)) |
| ch01 ex2 | `strcmp` returns 0, 11, -14 for `open-sesame`, `zzz`, `aaa` on this glibc; the C standard promises only the sign ([`ex2-answer.md`](ch01/ex2-answer.md)) |
| ch01 ex3 | at `0x401174` (`test eax,eax`) `p/d $eax` is 0, 11, -14; the `jne` at `0x401176` decides ([`ex3-answer.md`](ch01/ex3-answer.md)) |
| ch01 ex4 | one `write(1, ..., 21)`; 35 other trace lines (start-up and loader); no `socket`/`connect` ([`ex4-answer.md`](ch01/ex4-answer.md)) |
| ch01 ex5 | `strings -t x` says file offset `0x2027`; the code uses `0x402027`; difference `0x400000` is the first LOAD segment's address (`readelf -l`) ([`ex5-answer.md`](ch01/ex5-answer.md)) |
| ch01 ex6 | a complete four-entry investigation log ([`ex6-log.md`](ch01/ex6-log.md)); `check_ch01.py` re-runs its claims |
| ch01 challenge | `hello-vault`: length 10, XOR key `0x2a`, table `locked` at `0x402008`: passphrase `lantern-42`, derived by the checker from the binary alone ([`challenge-vault-log.md`](ch01/challenge-vault-log.md)) |
| ch01 doc | `strings`: default minimum length 4; `-t radix` prints offsets; `-a` whole file, `-d` data sections only; experiment `abc\0abcd\0` ([`doc-answers.md`](ch01/doc-answers.md)) |
| ch02 ex1 | `check_workbench.sh` exits 0 with every required tool `ok`; with `ltrace` off the `PATH` it prints `MISSING  ltrace (required)` and exits 1 ([`ex1-answer.md`](ch02/ex1-answer.md)) |
| ch02 ex2 | stripped vs unstripped: same functions and sizes except the symbol-only stub `_dl_relocate_static_pie`; `main` becomes `FUN_00401136`, `_start` becomes `entry`; imported names survive because `.dynsym` stays ([`ex2-answer.md`](ch02/ex2-answer.md)) |
| ch02 ex3 | decompiling the stripped binary by address gives the same body; only the name differs ([`ex3-answer.md`](ch02/ex3-answer.md)) |
| ch02 ex4 | `set print elements`: default 200, set to 64 ([`ex4-answer.md`](ch02/ex4-answer.md)) |
| ch02 ex5 | an 8 KiB write through a qcow2 overlay leaves the base hash unchanged; the overlay is larger than the data (clusters, tables) ([`ex5-answer.md`](ch02/ex5-answer.md)) |
| ch02 ex6 | one appended byte changes `sha256` and `size`, not `type` ([`ex6-answer.md`](ch02/ex6-answer.md)) |
| ch02 challenge | [`challenge-new-case.sh`](ch02/challenge-new-case.sh): creates `case-NAME/{sample,notes,out,work}`, read-only sample, log header from `record-sample.sh`, Ghidra function and string lists; refuses to overwrite; clear error for a missing sample |
| ch02 doc | Ghidra's own docs: minimum Java 25 JDK; `-deleteProject` / `-overwrite`; `-analysisTimeoutPerFile`; second import without `-overwrite` fails with `Found conflicting program file in project` ([`doc-answers.md`](ch02/doc-answers.md)) |
| ch03 ex1 | `out/notes.txt` is a PIE ELF (a copy of hello_pie): `identify.py` says ELF 64-bit x86-64, dynamic, not stripped, GCC 15.2.0, not packed; the name decides only what a file manager does ([`ex1-answer.md`](ch03/ex1-answer.md)) |
| ch03 ex2 | `hello_static` is 51 times larger than `hello_pie` (816,880 against 15,952 bytes): no INTERP/DYNAMIC and 11 program headers against 14; the C library is inside ([`ex2-answer.md`](ch03/ex2-answer.md)) |
| ch03 ex3 | `mystery_a` is a shared library (type DYN without DF_1_PIE, no interpreter), `mystery_b` a stripped PIE program, `mystery_c` a PE32+ console program importing kernel32.dll ([`ex3-answer.md`](ch03/ex3-answer.md)) |
| ch03 ex4 | [`ex4-entry-and-sections.py`](ch03/ex4-entry-and-sections.py) imports identify.py and prints the entry point (`0x1060`) and section count (31) of `hello_pie`, as `readelf -h` does |
| ch03 ex5 | with `UPX!` changed to `XPU!`: `upx -t` says "not packed by UPX"; identify.py falls back to "maybe: the bytes look compressed or encrypted" and still reports no sections; the program still runs and prints hello ([`ex5-answer.md`](ch03/ex5-answer.md)) |
| ch03 challenge | `out/invoice.pdf` is a UPX-packed static x86-64 ELF, 341,364 bytes packed and 816,920 unpacked (byte for byte the unpacked build), GCC 15.2.0, strings `ledger-2026-q3`, `usage: tool KEY`, `access granted ...` ([`challenge-report.md`](ch03/challenge-report.md)) |
| ch03 doc | EI_CLASS byte 4 (2 = 64-bit), EI_DATA byte 5 (1 = little-endian), `EM_RISCV` 243, `DF_1_PIE` 0x08000000, PE subsystem EFI application = 10, `IMAGE_FILE_DLL` = 0x2000 ([`doc-answers.md`](ch03/doc-answers.md)) |
| ch04 ex1 | `classify` at -O0: two conditional jumps (`jns`, `jne`: inverted source conditions) and two unconditional `jmp`s to the final `pop rbp`; the source is the three-way if/else ([`ex1-answer.md`](ch04/ex1-answer.md)) |
| ch04 ex2 | `scale` at -O1: `lea eax,[rdi+rdi*4]` then `lea eax,[rax+rax*1+0x7]` computes `x * 10 + 7`; scale(6) = 67 ([`ex2-answer.md`](ch04/ex2-answer.md)) |
| ch04 ex3 | the -O1 jump table at 0x402088 sends case 3 to 0x4011b2, which loads 0x402010 = "Thu"; cases 0 to 6 give Mon to Sun ([`ex3-answer.md`](ch04/ex3-answer.md)) |
| ch04 ex4 | [`ex4-calls-in-main.py`](ch04/ex4-calls-in-main.py): `main` of the stripped -O1 program is at 0x401220 and makes 12 calls, alternating own function and the `__printf_chk` PLT stub at 0x401030 ([`ex4-answer.md`](ch04/ex4-answer.md)) |
| ch04 ex5 | AT&T: `movl $0x1,-0x8(%rbp)`, `add %eax,-0x4(%rbp)`, `cmp -0x14(%rbp),%eax` ([`ex5-answer.md`](ch04/ex5-answer.md)) |
| ch04 challenge | mystery: a = popcount (`x &= x - 1` loop), b = gcd (Euclid, `idiv`), c = `h = h*31 + byte` from 7 (`shl 5; sub`), d = abs clamped to 100 (`neg; cmovs; cmovg`); verified against Python models ([`challenge-answer.md`](ch04/challenge-answer.md)) |
| ch04 doc | `LEA` leaves the flags alone (experiment `doc1-lea-flags.asm` exits 1 after `stc`; `add` clears the carry: exit 0); `endbr64` = f3 0f 1e fa; red zone used by leaf `max3`, `mov eax,0` (al) before `call printf` ([`doc-answers.md`](ch04/doc-answers.md)) |
| ch05 ex1 | the analysis adds 10 functions (8 -> 18): the four program functions, two PLT stubs and the PLT header, two start-up routines, one external; `ex1-answer.md` |
| ch05 ex2 | string -> function table (apply_fee: "Account frozen", "Insufficient funds"; main: the two printf strings), checked against the source; `ex2-answer.md` |
| ch05 ex3 | `FUN_00401160` is djb2 (5381, h*33 + c): `alice` -> 0f174dc3; `ex3-answer.md` |
| ch05 ex4 | account_t from the evidence: id 0, balance 4, flags 8, name 10, size 24; equals the compiler's `./offsets`; `ex4-answer.md` |
| ch05 ex5 | apply_fee has 8 basic blocks, one exit, three edges into it; `ex5-answer.md` |
| ch05 ex6 | `float_bits` decompiles to an identity function; gdb shows xmm0 = 1.5 and eax = 0x3fc00000; `ex6-answer.md` |
| ch05 challenge | vault: strlen 8, 'K' first, byte sum = 3 mod 7, key[1]^key[6] = 0x1f; key `KIgKpaVn`; `challenge-answer.md` |
| ch05 doc | `createBookmark` replaces an existing NOTE bookmark at the address; `doc-answer.md` |
| ch06 ex1 | m1 = x/16 (bias 15 for negatives, sar 4), m2 = (x*5)&0xff, m3 = abs, m4 = power-of-two test; my C agrees with the originals on all 2^32 inputs; `ex1-answer.md`, `ex1-mystery-solutions.c` |
| ch06 ex2 | clang -O2's closed form equals gcc -O0's loop for n = 1..100,000 and four large n, also where the 32-bit sum wraps (n >= 65537); `(n-1)*(n-2)` overflows int at n = 46343; `ex2-answer.md` |
| ch06 ex3 | `-fstack-protector-strong` protects only `readline` (1 of 24); `-all` protects all 24; `ex3-answer.md` |
| ch06 ex4 | table of constants kept for cases 0..5 plus 8, 20, 50 (a byte table); jump table for plus 100 / 1000; five comparisons for 0,10,...,50; `ex4-answer.md`, `ex4-switch-experiment.py` |
| ch06 ex5 | Microsoft x64, 7 arguments: `sub rsp,0x38`, args 5-7 at [rsp+0x20/0x28/0x30]; `ex5-answer.md` |
| ch06 ex6 | `get_y` shows `param_1 + 4 + param_2 * 8`; `apply` an indirect call through `ops_0` with the jump-table warning; the table holds the addresses of add, sub, mul; `ex6-answer.md` |
| ch06 challenge | c1 hash mixer, c2 array maximum, c3 bit reversal within its length; verified (c1 all 2^32, c3 2^26 random, c2 200000 arrays); `challenge-answer.md`, `challenge-solutions.c` |
| ch06 doc | `-fcf-protection` and `endbr64`: present by default on this Ubuntu, gone with `=none`; `doc-answer.md` |

*Build note for ch03 files:* `python3 -I ch03/check_ch03.py` (run `make` in `chapters/03-identifying-an-executable` first: it needs the samples in `out/`; they need gcc, upx, javac, ld.lld, llvm-mc, llvm-dlltool).

*Build note for ch04 files:* `python3 -I ch04/check_ch04.py` (run `make` in `chapters/04-reading-disassembly` first: it needs `out/`).

*Build note for ch05 files:* `python3 -I ch05/check_ch05.py` needs the chapter built (`make -C book_002/chapters/05-working-in-ghidra`) and Ghidra 12.2 with a JDK 25 (`GHIDRA_INSTALL_DIR`, default `/stuff/tools/ghidra`).

*Build note for ch06 files:* `python3 -I ch06/check_ch06.py` builds the chapter and takes about two minutes (it compares functions on all 2^32 inputs).
