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

| ch07 ex1 | `TALLY_AUDIT`: with it set, `tally` writes `audit: read 6, skipped 1` to standard error (found from the `getenv` import, the string, the decompiler); `ex1-answer.md` |
| ch07 ex2 | `-t 2 samples/scores.txt` prints `best 2 of 6 scores:` / `1. margaret 99` / `2. grace 97`: the comment line fails `sscanf` and is skipped; `ex2-answer.md` |
| ch07 ex3 | `Protocols:` -> the function at Ghidra `0x11e5b0` = file `0x1e5b0` = `tool_version_info` (656 bytes in Ghidra); `ex3-answer.md` |
| ch07 ex4 | curl's `main` calls `globalconf_init`, `globalconf_free`, `errorf`, `operate`, `tool_init_stderr` and, itself, `fcntl`, `open`, `signal`; `ex4-answer.md` |
| ch07 ex5 | the three biggest functions: `getparameter` 18,785, `config2setopts` 11,240, `http_rw_hd.isra.0` 6,795 (Ghidra sizes); `ex5-answer.md` |
| ch07 ex6 | curl imports sockets and `getpwuid`; it imports no `fork`/`execve`/`system`/`popen`; `ex6-answer.md` |
| ch07 challenge | `relay-stripped`: the hidden command is `sweep`, enabled by `--maintenance`, printing `sweep complete: 7 files removed`; `challenge-findings.md` |
| ch07 doc | `nm`: `U` undefined, `T`/`t` text (global/local), `w` weak, `-D` dynamic symbols; `nm` on the stripped file says `no symbols`, `nm -D` lists the imports; `doc-answers.md` |
| ch08 ex1 | first comparison of `tally`'s `qsort`: `by_score(grace 97, linus 78)` returns -19; `ex1-answer.md` |
| ch08 ex2 | `0x4011a5` is in `month_end`; the fee is `if (balance < 2000) balance -= 5` (`cmp eax,0x7cf; jg`); `ex2-answer.md` |
| ch08 ex3 | the `sockaddr` bytes `02 00 46 a7 7f 00 00 01` = AF_INET, port 18087 (0x46a7, big-endian), 127.0.0.1; `ex3-answer.md`, `ex3-bytes.gdb` |
| ch08 ex4 | seven calls of the write callback for `big.bin`: six of 16,384 bytes and one of 1,696 (`CURL_MAX_WRITE_SIZE`); `ex4-answer.md` |
| ch08 ex5 | one `write` when the output is a pipe (fully buffered), found with `catch syscall write` and with `strace`; `ex5-answer.md`, `ex5-writes.gdb` |
| ch08 ex6 | `-V` uses the same version printer: hit counts 1, 1, 1; `ex6-answer.md` |
| ch08 challenge | `guard2`: a `TracerPid` check in `/proc/self/status` plus the `ptrace` self-trace; `challenge-guard2.gdb` redirects the `openat` path and sets the `ptrace` result to 0; prints `access code: 2718`; `challenge-answer.md` |
| ch08 doc | `catch syscall group:network`: 21 syscalls; the first stop in curl is `socket` (41) with family 1 (AF_UNIX), made inside the C library (nscd); `doc-answers.md` |
| ch09 ex1 | `main` reserves 0x88 bytes and calls `fgets(rbp, 0x80, stdin)` with `rbp = rsp`: a **128-byte** stack buffer (`fgets` stores at most 127 characters plus the zero); the size comes from the call's argument, not the frame ([`ex1-answer.md`](ch09/ex1-answer.md)) |
| ch09 ex2 | `handle_line` passes 16 to `copy_name`, which bounds its loop at n - 1: the longest surviving name is **15** characters, upper-cased; a 30-character name prints `ABCDEFGHIJKLMNO` ([`ex2-answer.md`](ch09/ex2-answer.md)) |
| ch09 ex3 | `watchlog.py` on `handle_line`: `line[0]` is read twice by `handle_line`, read by `copy_name` (it is `word[0][0]`), overwritten by the next `fgets` (libc), read again: the buffer is reused ([`ex3-answer.md`](ch09/ex3-answer.md)) |
| ch09 ex4 | `OK SPROCKET-WITH-A 10 83ee705b`: price 10 = qty*3 + 1 gives **qty 3**; subtracting `((h ^ 3) * 33) mod 2^32` from the checksum gives **code 0xbeef**; the model confirms ([`ex4-answer.md`](ch09/ex4-answer.md)) |
| ch09 ex5 | the `http://` URL has the same six frames as `file://` (`curl_url_set` <- `config2setopts` <- `create_single` <- `create_transfer` <- `operate` <- `main`); the largest is `config2setopts`, **11,346 bytes** ([`ex5-answer.md`](ch09/ex5-answer.md)) |
| ch09 ex6 | `-H 'X-Lab: 1'` grows the request from 88 to **98** bytes = 8 + CRLF, placed after `Accept` ([`ex6-answer.md`](ch09/ex6-answer.md)) |
| ch09 challenge | `mystery_pipe`: `rotl8(c ^ K[i % 8], i % 3 + 1)` with an 8-byte key at 0x402010; the secret is **`the key is under the third stone`**; the real program re-encodes it to `cipher.hex` ([`challenge-answer.md`](ch09/challenge-answer.md), [`challenge-decode.py`](ch09/challenge-decode.py)) |
| ch09 doc | x86-64 has **four** debug address registers (DR0-DR3); the fifth access watchpoint fails with `Could not insert hardware watchpoint 6.` / `You may have requested too many hardware breakpoints/watchpoints.` ([`doc-answers.md`](ch09/doc-answers.md), [`doc-watchpoints.gdb`](ch09/doc-watchpoints.gdb)) |
*Build note for ch09 files:* `python3 -I ch09/check_ch09.py` (run `make` in `chapters/09-following-data-through-a-program` first: it needs `out/`).
| ch10 ex1 | `curl_url_set`: direct calls + `endbr64`; `tool_write_cb`: `endbr64` + a `lea` (only the `lea` if the marker is missing); `Curl_http_done`: `endbr64` + a relocation in the protocol table ([`ex1-answer.md`](ch10/ex1-answer.md)) |
| ch10 ex2 | the `file` scheme entry is at 0xbd780, its table (0xbd3c0) has 17 slots, 5 filled (0, 1, 2, 4, 11); `do_it` is slot 1 as for HTTP ([`ex2-answer.md`](ch10/ex2-answer.md)) |
| ch10 ex3 | `curl_url_set` has **45** direct call sites in **16** functions and its address is never taken ([`ex3-answer.md`](ch10/ex3-answer.md), [`ex3-callsites.py`](ch10/ex3-callsites.py)) |
| ch10 ex4 | `data->conn->scheme->run->do_it`: offsets 0x10 (`Curl_easy.conn`), 0x40 (`connectdata.scheme`), 0x8 (`Curl_scheme.run`), 0x8 (`Curl_protocol.do_it`), checked with `gdb ptype /o` ([`ex4-answer.md`](ch10/ex4-answer.md)) |
| ch10 ex5 | `Curl_http_done`: (pointer, 32-bit status, bool) -> status; the bool shows only in `test r13b, r13b` ([`ex5-answer.md`](ch10/ex5-answer.md)) |
| ch10 ex6 | `sigmatch.py` with reference and target swapped: the same 882 matches, 1,079 candidates ([`ex6-answer.md`](ch10/ex6-answer.md)) |
| ch10 challenge | six prototypes incl. a hidden-result-pointer function (`make_big`) and a variadic one (`logf_like`); the guesser is wrong on both by design ([`challenge-answer.md`](ch10/challenge-answer.md), [`recovered_challenge.h`](ch10/recovered_challenge.h)) |
| ch10 doc | SysV ABI: a returned structure larger than 16 bytes uses a hidden pointer in `rdi` and returns it in `rax`; `al` = number of vector registers used by a variadic call; verified in the compiler's assembly ([`doc-answers.md`](ch10/doc-answers.md), [`doc-sret.c`](ch10/doc-sret.c)) |
*Build note for ch10 files:* `python3 -I ch10/check_ch10.py` (run `make` in `chapters/10-recovering-functions-and-interfaces` first: it needs `out/` and the Ghidra project).
| ch11 ex1 | `main` stores id=1 (dword@0), kind=7 (byte@4), qty=3 (word@6) and "bolt" (qword@8) into record 0; price (double) at 0x18 is read by `total_value`; the answer key (`ptype /o struct item`) agrees ([`ex1-answer.md`](ch11/ex1-answer.md)) |
| ch11 ex2 | the record loop steps by 0x20 and reads +6 and +0x18; the column loop uses scales 2 and 8; for n = 1,000,000: 32 MB against 10 MB, 3.2 times ([`ex2-answer.md`](ch11/ex2-answer.md)) |
| ch11 ex3 | `curl_slist_free_all` (file address 0x4b9d0): reads next at +8 before freeing, frees data (+0) then the node, until next is null ([`ex3-answer.md`](ch11/ex3-answer.md)) |
| ch11 ex4 | tags 1 (circle, double at +8), 2 (rect, doubles at +8 and +0x10), 3 (segment, ints at +8, +0xc, +0x10, +0x14); every other tag returns -1.0 ([`ex4-answer.md`](ch11/ex4-answer.md)) |
| ch11 ex5 | Bird's vtable at 0x402020 and Dog's at 0x402050: both override the destructors and `name()`; only Bird overrides `legs()`, Dog's slot is `Animal::legs` (0x401442) ([`ex5-answer.md`](ch11/ex5-answer.md)) |
| ch11 ex6 | struct a: c@0 d@8 e@16 f@20 size 24; b: d@0 f@8 c@12 e@13 size 16; c: c@0 s@2 e@4 l@8 t@16 size 24 ([`ex6-answer.md`](ch11/ex6-answer.md)) |
| ch11 challenge | `inventory`: sample {u64 t@0; i16 v[3]@8; u8 ok@14} size 16; chunk {next@0; u32 used@8; u8 data[28]@12} size 40 (calloc 0x28); cmd {u8 op@0; union at +4: read{addr@4,len@8}, write{addr@4,val@8}, wait{ms@4}} size 12 ([`challenge-answer.md`](ch11/challenge-answer.md)) |
| ch11 doc | `ptype /o` prints bit-fields as BYTE: BIT (a at 0:0, b at 0:3, c at 1:0, a 4-bit hole, x at 4, size 8) ([`doc-answers.md`](ch11/doc-answers.md)) |
*Build note for ch11 files:* `python3 -I ch11/check_ch11.py` (builds the samples it needs through `make` in `chapters/11-reconstructing-data-structures`; it needs the case study built (`make -C book_002/case-study`) for the curl copies and gdb).
| ch12 ex1 | `first_negative` (0x4012f0): 7 blocks, 8 edges, 3 decisions, complexity 4; loop head 0x401300, back edge 0x401306 -> 0x401300 ([`ex1-answer.md`](ch12/ex1-answer.md)) |
| ch12 ex2 | table at 0x402160 -> op_add (+10), op_mul (*3), op_neg, op_sq; `ja` is unsigned so a command of 4 or of -1 (0xffffffff) gives -999 ([`ex2-answer.md`](ch12/ex2-answer.md)) |
| ch12 ex3 | `next_state` at 0x402180 = 1 4 4 4 4 / 1 2 4 4 4 / 4 4 2 3 4; "a=1;" -> 0,1,2,2,3 with one digit; the binary agrees with a model on nine inputs ([`ex3-answer.md`](ch12/ex3-answer.md)) |
| ch12 ex4 | the cleanup ladder 0x4014c1 (free) / 0x4014c9 (fclose) / 0x4014d1 (return): fopen fails -1, malloc fails -1 (enters one rung lower), fgets fails -2, too long -3, success 0; verified by calling the function from gdb ([`ex4-answer.md`](ch12/ex4-answer.md)) |
| ch12 ex5 | `signal(10, 0x401293)`; the handler stores edi into the global at 0x4040e0 (`got_signal`) ([`ex5-answer.md`](ch12/ex5-answer.md)) |
| ch12 ex6 | a refused connection writes the states 2, 3, 4, 14, 15 (then 14 again when the handle is removed): CONNECTING -> COMPLETED is set by `is_finished`, outside the handlers ([`ex6-answer.md`](ch12/ex6-answer.md)) |
| ch12 challenge | the stack machine `vm`: ten opcodes (HALT PUSH ADD SUB MUL DUP SWAP JNZ OUT NEG), JNZ relative to the next instruction; a Python model agrees with the binary on 300 random programs ([`challenge-answer.md`](ch12/challenge-answer.md)) |
| ch12 doc | `fib` uses callee-saved rbx and r14 (pushed/popped); keeping the partial result in caller-saved rdx gives a wrong answer (5 instead of 55) ([`doc-answer.md`](ch12/doc-answer.md)) |
*Build note for ch12 files:* `python3 -I ch12/check_ch12.py` (builds the samples through `make`; needs gdb, ltrace, gcc, python3 and the case study built).
| ch13 ex1 | the `read` of the configuration file shows its format (`key=value` lines); with no `peer=` line there is no `socket` and no `connect` ([`ex1-answer.md`](ch13/ex1-answer.md)) |
| ch13 ex2 | `spawner`: runs `/bin/echo`, receives `SIGCHLD` then `SIGUSR1`, exits 0 ([`ex2-answer.md`](ch13/ex2-answer.md)) |
| ch13 ex3 | `close(3)` then an open that returns 3 again: the kernel hands out the lowest free descriptor; 3 is `/etc/passwd` at the end ([`ex3-answer.md`](ch13/ex3-answer.md)) |
| ch13 ex4 | `syscalls.sh` finds only `socket` (41); `callers.sh` finds `connect` 42, `sendto` 44, `recvfrom` 45 as the last argument of `__syscall_cancel` ([`ex4-answer.md`](ch13/ex4-answer.md)) |
| ch13 ex5 | `fetchsample`: HTTP/1.0, `Host: localhost`, nothing else; curl: HTTP/1.1, `Host: 127.0.0.1:PORT`, `User-Agent: curl/8.23.0`, `Accept: */*` ([`ex5-answer.md`](ch13/ex5-answer.md)) |
| ch13 ex6 | the first `malloc` creates the heap (`brk(NULL)` then a `brk` 135168 bytes higher); `malloc(1 MiB)` is an `mmap` of 1052672 bytes (+4096) ([`ex6-answer.md`](ch13/ex6-answer.md)) |
| ch13 challenge | the complete interface table of `unknown2`: `TOOL_CONF` (default `./tool.conf`), keys `log` (default `tool.log`) and `peer`, TCP to `127.0.0.1:PEER` with `ping\n`, `uname`, 10 ms `nanosleep`, exit statuses 0, 4, 5 ([`challenge-table.md`](ch13/challenge-table.md)); every row re-derived by `check_ch13.py` |
| ch13 doc | `strace -y` shows `socket:[inode]`, `-yy` both ends of the TCP socket; `O_CLOEXEC`; `SIGKILL` and `SIGSTOP` cannot be caught, `SIGCHLD` is ignored by default ([`doc-answers.md`](ch13/doc-answers.md)) |
*Build note for ch13 files:* `python3 -I ch13/check_ch13.py` (run `make` in `chapters/13-system-and-library-interfaces` first, and build the case study: `make -C case-study`). The two Ghidra analyses of the static program take about a minute each the first time.
