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

| ch14 ex1 | `elfdemo_nopie`: four `LOAD` segments, image 0x400000-0x404160 (16,736 bytes), 0x128 zero-filled bytes = `.bss` 0x120 + 8 alignment; `ex1-answer.md` |
| ch14 ex2 | `elfdemo` needs `libgreet.so` and `libc.so.6`, `RUNPATH $ORIGIN`; without the library the loader says "error while loading shared libraries: libgreet.so: cannot open shared object file"; `ex2-answer.md` |
| ch14 ex3 | `tp`'s `RELATIVE` addend 0x4018 = `&table[2]`; the `greet` `JUMP_SLOT` is entry 3 of `.got`; `ex3-answer.md` |
| ch14 ex4 | `elfparse.py` and `readelf -l` agree on curl and libgreet.so; both have `R`, `R E`, `R`, `RW` LOAD segments; `ex4-compare-phdrs.py`, `ex4-answer.md` |
| ch14 ex5 | `elfdemo_nosections`: same dynamic section and 13 relocations as the stripped file; `readelf -r` needs `--use-dynamic`; `ex5-answer.md` |
| ch14 ex6 | `ex6-survey.py DIR`: kind, NEEDED, RUNPATH/RPATH and executable-stack of every ELF file in a directory; `ex6-answer.md` |
| ch14 challenge | `out/plugin`: soname `libplug.so.3`, needs libm and libc, `RUNPATH /opt/plug/lib`, six versioned exports (`PLUG_1.0` x4, `PLUG_2.0` x2), two constructors and two destructors, `apply` not exported; `challenge-answer.md` |
| ch14 doc | `STV_HIDDEN` becomes `LOCAL` at link time; `.dynsym`'s length from `DT_GNU_HASH` (`doc2-dynsym-count.py`); `DF_1_PIE` = 0x08000000; `doc-answers.md` |
| ch16 ex1 | `libuser` has `RUNPATH`, `libuser_old` has `RPATH` (same `$ORIGIN/lib`): `LD_LIBRARY_PATH=out/alt` changes `libuser` to 63 but not `libuser_old` (42); `man ld.so` search order; `ex1-answer.md` |
| ch16 ex2 | `lazy_now` (`-z now`): at `main` the GOT slot `0x403fe8` already points into libc; `pie_hello` has 5 `GLOB_DAT`, 1 `JUMP_SLOT`, 3 `RELATIVE`; `ex2-answer.md` |
| ch16 ex3 | `greeter` reads `GREET_MODE` then `GREET_NAME` (found with the `getenv` shim); `loud`/`quiet`/other give `HELLO, world!` / `hello, world` / `hello world`; `ex3-answer.md` |
| ch16 ex4 | static vs dynamic: 12,480 vs 816,880 bytes, 1 vs 0 `NEEDED`, 1 `JUMP_SLOT` vs 22 `IRELATIVE`, 1,925 `nm` symbols; the time shim changes `clock` (1970) but not `clock_static` (2026); `ex4-answer.md` |
| ch16 challenge | `plughost`: `$PLUG_DIR/libNAME.so` (default `./out`), symbol `NAME_apply`, prints the result; `greet 5` is 16, `shout 5` is 25; own plugin `libdouble.c` gives `double 21` = 42; `challenge-findings.md`, `libdouble.c` |
| ch16 doc | `man ld.so` `LD_BIND_NOW`: `ldorder.py out/lazy` says AFTER, with `LD_BIND_NOW=1` BEFORE; `doc-answers.md` |
| ch17 ex1 | `Tally.class`: `weight` is `n < 0 ? 2*-n : n`, `label` maps total/100 to small/medium/large, total capped at 1000; `5 -7 20` is `39 small`, `600 450` is `1000 large`; `ex1-answer.md` |
| ch17 ex2 | `ledger.pyc`: functions `parse`, `total`, `LIMIT` = 500; flags names with amount above (not equal to) the limit; `800 bob`, `500 -`; `ex2-answer.md` |
| ch17 ex3 | `calc.wasm`: import `env.report`, exports `gcd`, `steps`, `calls`, memory; `gcd 48 18` = 6; `steps 6` = 8 reporting 6 3 10 5 16 8 4 2; data `calc v1` at 16; `ex3-answer.md` |
| ch17 ex4 | `jit.sh`: `Hot.step` is compiled at tiers 3 and 4 by default, never with `-Xint`, tier 1 with `-XX:TieredStopAtLevel=1`; same output; `ex4-answer.md` |
| ch17 challenge | three locks: `Vault.class` code `falcon`; `gate.pyc` codes `nnpplc` and `nnppls` (`solve_gate.py`); `lock.wasm` code 1702809823 (`solve_lock.py`); `challenge-findings.md` |
| ch17 doc | JVMS: magic `0xCAFEBABE`, major 69 = Java SE 25, `ireturn` = 0xac (last byte of `weight`'s code); Python magic `2b0e0d0a`; `doc-answers.md` |
| ch23 ex1 | the four unknown files: ZPK v2 (`5a504b02`), QSB (`file` says `data`), gzip (`1f8b08`), ELF (`7f454c46`); `ex1-answer.md` |
| ch23 ex2 | `tiny.txt` entry decoded by hand: name 8, stored, raw 3 and stored 3 (big endian), CRC `7a7a6fed` LE = 0xed6f7a7a; `ex2-answer.md` |
| ch23 ex3 | a changed stored byte fails the file checksum; with the entry CRC fixed it still does; with both fixed the altered archive is valid; `ex3-answer.md` |
| ch23 ex4 | RLE is used only when strictly smaller; runs are cut at 255 (`ff 61 01 61` for 256 bytes); `ex4-answer.md` |
| ch23 ex5 | `ZPK_MTIME` (found with `strings`) sets the 4 time bytes at offset 26; default 1700000000; `ex5-answer.md` |
| ch23 ex6 | one `0xedb88320` immediate, in a 256 x 8 table-building loop; `ZPK` is invisible to `strings -n 5`, found with `-n 3`; `ex6-answer.md` |
| ch23 ex7 | `wild.zpk` entry 1: 318 -> 63 bytes, zlib header `78 da` (level 9; levels 6 and 1 give `78 9c`, `78 01`); `ex7-answer.md` |
| ch23 challenge | QSB: magic `d7 QSB 0d 0a`, version 3, TLV items with LEB128 lengths, trailer `ff 04` + Adler-32 LE; `challenge-spec.md`, `qsb_parse.py`, `challenge-expected-{1,2}.txt` |
| ch23 doc | RFC 1950 CMF/FLG and the level hint, RFC 1952 gzip header, `file --mime-type`, `gzip -n`; `doc-answers.md` |
| ch24 ex1 | the HELLO frame `01 01 00 07 4b5650 01 6b7663 3f` decoded: type, seq, big-endian length, payload, checksum 0x23f -> 0x3f; `ex1-answer.md` |
| ch24 ex2 | GET `ab` seq 9 = `03 09 00 02 61 62 d1` (sum mod 256); `ex2-answer.md` |
| ch24 ex3 | the server echoes seq and does not check it (seq 200 echoed, the same seq twice answered twice); `kvc` wraps modulo 256 (the 256th request has seq 0); `ex3-answer.md` |
| ch24 ex4 | HELLO+SET+GET in one send get three answers; the client reads a 4-byte header, then length+1 bytes; `man 7 tcp` says no record boundaries; `ex4-answer.md` |
| ch24 ex5 | values up to 64 bytes (65: ERROR 3), 8 keys (the 9th: ERROR 7; overwriting is still allowed); WELCOME announces only the first; `ex5-answer.md` |
| ch24 ex6 | UDP: `sendto`/`recvfrom` with no `connect`; `KVP?` answered by `KVP1 tcp=PORT`; any other datagram gets no answer; `ex6-answer.md` |
| ch24 challenge | `kvd2`: discovery says `KVP2`; HELLO version 2 enables 0x06 COUNT (answer 0x85, u16 BE) and 0x07 APPEND; found by scanning all 256 types (`kvp2_scan.py`); `challenge-kvp2.md` |
| ch24 doc | `man 7 tcp`/`7 udp` on boundaries, `man 2 recv` `MSG_WAITALL`, RFCs 9293/768/9112 (not fetched); `doc-answers.md` |
| ch25 ex1 | `unknown-1` = Cortex-M (vector table SP `0x20005000`, odd reset), `unknown-2` = RISC-V (`lui`, words ending in `11`), `unknown-3` = AVR (`0c94` jmp table); `binwalk -Y` was wrong for all three; `ex1-answer.md` |
| ch25 ex2 | the squashfs section holds `etc/shadow-ish` with the operator's secret; `ex2-answer.md` |
| ch25 ex3 | `debug_uart=disabled`, `service_pin=4711` (zlib section); 4711 also in the AVR string `service-code=4711`; `ex3-answer.md` |
| ch25 ex4 | `main` writes `0xc5`, `0xc4` (UBRR0 = 103), `0xc1`; 16 MHz gives 9615 baud, i.e. 9600; `ex4-answer.md` |
| ch25 ex5 | `key_ok`: h = 0x1505, four times rotl 5 plus byte, compare with `0x507195e6` (compiled to add, `clz`, shift); the capital-letter key is `ACME`; `ex5-answer.md` |
| ch25 ex6 | flipping a header bit makes the loader print `bad header checksum`; repairing the sum boots (version 1.3); `ex6-answer.md` |
| ch25 challenge | `device2.img`: `NOVA`, big-endian, 10-byte table entries, AVR code, gzip release notes, data XOR 90; maintenance password `ember-37`; `challenge-findings.md`, `challenge_solution.py` |
| ch25 doc | `UDR0` = `0xC6` (datasheet, `iom328p.h`, the firmware's `sts`); formula 16 MHz/(16 x 104) = 9615; `virt` serial at `0x10000000` (`dtb.py`); `doc-answer.md` |
*Build note for ch25 files:* `python3 -I ch25/check_ch25.py` builds the chapter (`make -C book_002/chapters/25-firmware-and-embedded-reverse-engineering`); `challenge_solution.py` sits next to the checker and is imported by it.
| ch26 ex1 | stripped static `keycheck`: `main` = `0x4018a5` (from `_start`'s `mov rdi`), compared with `ember-37`, via the stub `0x401120` filled by an IRELATIVE relocation with the resolver `0x4130d0` (`strcmp`); `ex1-answer.md` |
| ch26 ex2 | `sigmatch.py` names 45% of the functions with a different program as the reference and 98% with the unstripped twin; `ex2-answer.md` |
| ch26 ex3 | `keycheck_bent` is packed (no sections, FileSiz 0x1000 / MemSiz 0xb7268, entropy 8.00, `upx -d` refuses); `unpack.gdb` dumps it at the first `write`; the key is `ember-37`; `ex3-answer.md` |
| ch26 ex4 | stripped `antidebug_s`: the three calls of `main` (`0x4012c8`, `0x4013a1`, `0x401296`) made to return 0 under gdb print `clean: token=ZX-4711`; `ex4-answer.md` |
| ch26 ex5 | `flat` state edges `0->1 1->2 1->8 2->3 2->4 3->6 4->5 4->8 5->6 6->7 7->1`; state 9 never reached (opaque predicate); `ex5-answer.md` |
| ch26 ex6 | `selfmod` hash is `h*31+c`, target `0x8f6a7aff`; meet in the middle finds `igahadby` (and others); `ex6-answer.md`, `ex6_keygen.py` |
| ch26 ex7 | `vm1`: eight equations `((c ^ a) + b) mod 256 == t`; key `mosaic-5`; `ex7-answer.md`, `ex7_solve.py` |
| ch26 challenge | `vm2` (stripped, other numbering, a rotate): opcode map `0=eq,1=roli,2=end,3=addi,4=xori,5=loadin`; key `quartz-9`; `challenge-vm2.md`, `challenge_vm2.py` |
| ch26 doc | `PTRACE_TRACEME` success makes the parent the tracer (`TracerPid` = parent pid), so `antidebug` calls it last; `upx -l` 735512 -> 265500, `-l`/`-t` refuse the bent file; which gdb script uses which command; `doc-answer.md` |
*Build note for ch26 files:* `python3 -I ch26/check_ch26.py` builds the chapter (`make -C book_002/chapters/26-difficult-samples all out/keycheck.functions`) and needs Ghidra for the function list.

| ch15 ex1 | `widget_add` RVA 0x1310 = file offset 0x910, bytes `8d 04 11 c3` = `lea eax,[rcx+rdx*1]; ret`; `ex1-answer.md` |
| ch15 ex2 | `WriteFile`: ILT slot 0xe0e8, IAT slot 0xe2a8 = file offset 0x9ea8 = VA 0x14000e2a8; in the file the slot holds the RVA of the hint/name entry (hint 1608); `ex2-answer.md` |
| ch15 ex3 | the export directory walked by hand (`ex3-export-walk.py`): 7 address slots, 3 names, `widget_sleep` a forwarder (ordinal 3), ordinal 7 has no name; `ex3-answer.md` |
| ch15 ex4 | 31 `DIR64` relocations, all inside the image; the first `names` entry would hold 0x7ffa00004000 at base 0x7ffa00000000; `ex4-reloc-check.py`, `ex4-answer.md` |
| ch15 ex5 | resources of `pedemo.exe`: string 2, the RCDATA `config=alpha;mode=fast`, version 1.2.3.4; UTF-16 found by `strings -el` inside `.rsrc`; `ex5-answer.md` |
| ch15 ex6 | MinGW (DWARF in sections, no debug directory) vs Clang + lld (CodeView, PDB, `.buildid` holds the debug directory); GUID of the exe equals the PDB's; `ex6-answer.md` |
| ch15 challenge | `out/mystery.dll`: base 0x10000000, `NX_COMPAT` only, 4 named/ordinal exports + 2 forwarders, ordinal 20 unnamed, imports `MessageBoxA` that only dead code in `DllMain` calls (reason 0x99), non-standard section `.cfg` with an endpoint string; `challenge-answer.md` |
| ch15 doc | RVA to offset formula; relocation types 10 and 0 (blocks padded to 4 bytes); `DllCharacteristics` values; `doc-answers.md` |
| ch18 ex1 | `symdemo.exe`, `hello_mingw.exe`: x64 PE32+ console, base 0x140000000; `mystery18.exe`: x64 PE32+ GUI, base 0x400000 (`pe_info.py`, `llvm-objdump -p`); `ex1-answer.md` |
| ch18 ex2 | DllCharacteristics 0x8160 (lld-link defaults), 0x0160 (MinGW: no TERMINAL_SERVER_AWARE), 0x8000 (`mystery18`: no ASLR, no NX); `ex2-answer.md` |
| ch18 ex3 | one letter changed in the source gives a different PDB GUID and symbol-server key; the old PDB is rejected (`guidmatch.py`); rebuilding unchanged gives the same GUID (`/brepro`); `ex3-answer.md` |
| ch18 ex4 | Ghidra: 7 named functions with the PDB beside the file, 4 (`FUN_...`, `entry`) without it or without `/debug`; `ex4-answer.md` |
| ch18 ex5 | MinGW DWARF in nine `.debug_*` sections: `gdb` finds `add` in the unstripped file (266019 bytes), not in the stripped one (41984); `ex5-answer.md` |
| ch18 ex6 | QEMU `-nic none` creates no device, `-nic user,restrict=on` a restricted user network (`netcheck.sh`, QEMU started paused); `ex6-answer.md` |
| ch18 challenge | `mystery18.exe`: GUI, imports KERNEL32 ExitProcess/GetTickCount and USER32 MessageBoxA, DllCharacteristics 0x8000, PDB name `C:\build\vault\release\mystery18.pdb`; `challenge-findings.md` |
| ch18 doc | `0x8000` = TERMINAL_SERVER_AWARE; RSDS record layout (age at +20, path at +24); symbol-server key layout; `doc-answers.md` |
| ch19 ex1 | at `break *triple`: `rcx` = 1, `[rsp]` = `main+48`, `x` garbage (ecx is spilled by the prologue); `ex1-answer.md` |
| ch19 ex2 | watchpoint on `counter`: 100 -> 118, reported at line 33 (after the write on line 32); exit status in octal `022`; `ex2-answer.md` |
| ch19 ex3 | `total_weight` unwind data (prolog 8: push rbp, set_fpreg, alloc 16): return address at `[rbp+8]`, `rbp - rsp` = 16; `ex3-answer.md` |
| ch19 ex4 | `faults div0`: C0000094 at image+0x1616 = `idivl` in `crash_divide`; `ex4-answer.md` |
| ch19 ex5 | `plug_scale`: `calls` 0 then 1, returns 41 and 52; `ex5-answer.md` |
| ch19 ex6 | `handle SIGSEGV nopass`: the same instruction faults again; `ex6-answer.md` |
| ch19 challenge | `crashme.exe`: 3 -> C0000005 at 0x151E, 7 -> C0000094 at 0x1534, 9 -> E0000009 (Wine address); all in `stage_c` (0x14f5..0x1566); chain main -> stage_a -> stage_b -> stage_c; `challenge-findings.md`, `challenge-chain.gdb` |
| ch19 doc | `man winedbg --no-start`; x64 convention: 32-byte shadow space, 5th arg at rsp+0x20 at the call; gdb `handle ... nopass`; `doc-answers.md` |
| ch20 ex1 | `ReadFile` -> `NtReadFile`; `GetFileAttributesW` -> `NtQueryAttributesFile` (Wine's relay trace, `apitrace.py`); `ex1-answer.md` |
| ch20 ex2 | the two handle lines (a duplicate is a second handle to the same file); `ntdirect`: NtClose 0xC0000008 -> Win32 error 6; `ex2-answer.md` |
| ch20 ex3 | `reg` add/query/delete succeed, a missing key gives status 1; `RegSetValueExA` -> `NtSetValueKey`, `RegDeleteKeyA` -> `NtOpenKeyEx`, `NtDeleteKey`, `NtClose`; `ex3-answer.md` |
| ch20 ex4 | the decoy `plug2.dll` in the current directory is loaded (63, not 42); with no copy the load fails; `ex4-answer.md` |
| ch20 ex5 | Windows: args 5 and 6 of `six` at `[rsp+0x28]`, `[rsp+0x30]`, `sizeof(long)` 4; Linux: six registers, 8; `ex5-answer.md` |
| ch20 ex6 | Windows saves `rdi`, `rsi`, `xmm6` (callee-saved); Linux `clobber` is just `ret`; `ex6-answer.md` |
| ch20 challenge | `unknown20.exe`: `UNKNOWN20_LEVEL`, `UNKNOWN20_HOLD`, event `Local\book2-unknown20` (second copy exits 3), `HKCU\Software\BookTwo\Unknown\Mode`, `C:\ch20-unknown.txt`, `plug2.dll` at level >= 2, exit status = level; `challenge-findings.md` |
| ch20 doc | DLL search order (current directory searched), `CREATE_ALWAYS` and `ERROR_ALREADY_EXISTS`, `REG_SZ` 1 / `REG_DWORD` 4; `doc-answers.md` |
| ch21 ex1 | `greeter`: no argument `hello, world` exit 5; `Ada` exit 3; `--version` exit 0; env `GREETER_NAME` used only without an argument; `CreateFileA("greeter.log", 4, 1, NULL, 4, 0x80, NULL)` = FILE_APPEND_DATA, FILE_SHARE_READ, OPEN_ALWAYS, NORMAL; same on Windows 11; `ex1-answer.md` |
| ch21 ex2 | menu IDs 101 Click, 102 Reset, 104 Exit, 103 About (+ button 110 shares 101's handler); Exit calls `DestroyWindow`, next message `WM_DESTROY`; `ex2-answer.md` |
| ch21 ex3 | resources MENU 100, DIALOG 300, STRING block 13, RCDATA 310 (`limit=5`), VERSION 1; strings 201-204; ID 204 never loaded; `ex3-answer.md` |
| ch21 ex4 | `host.exe` imports only KERNEL32+msvcrt; `plugin.dll` imports `helper.dll`; without helper.dll `LoadLibraryA` fails: `cannot load plugin.dll`, exit 2 (Wine and Windows 11); cdb shows plugin.dll then helper.dll; `ex4-answer.md` |
| ch21 ex5 | class `ClickerWindow`, title ID 201, 260x140, style `0xcf0000`, wnd_proc `0x14000157b`, BUTTON style `0x50000000`, id `0x6e`; `ex5-answer.md` |
| ch21 ex6 | `pe.py imports` agrees with `llvm-readobj --coff-imports` for all six files (clicker: KERNEL32 17, msvcrt 27, USER32 19); `ex6-answer.md` |
| ch21 challenge | `badge.exe`: hidden option `--night` (UTF-16 string; message 7 in the string table) prints `night shift: doors lock at 22:00`, exit 42; `challenge-answer.md` |
| ch21 doc | `GetMessage` returns >0, 0 (WM_QUIT), -1 (error); the compiled loop is `call rsi; test eax,eax; jg`; `doc-answer.md` |
| ch22 ex1 | table: sizes 16,552 / 240,128 bytes; entry `0x10b0` / RVA `0x1420`; 31 section headers / 16 sections; 13 / 51 imports; `ex1-answer.md` |
| ch22 ex2 | nine arguments: System V reads g,h,i at `[rsp+8]..[rsp+0x18]`; Microsoft x64 at `[rsp+0x38]..[rsp+0x58]` (0x28..0x48 plus two pushes); `ex2-sum9.c`, `ex2-answer.md` |
| ch22 ex3 | missing file and directory: same message/exit 1 on both; Linux: ENOENT, and EISDIR from the read; Windows: error 2 and error 5 (ACCESS_DENIED) from `CreateFileA`; `ex3-answer.md` |
| ch22 ex4 | the seam: `plat_read_file` (open/read/close; CreateFileA/ReadFile/CloseHandle), `plat_binary_stdout` (CRT `_setmode`); `count_text` and `main` portable; `ex4-answer.md` |
| ch22 ex5 | clang jump table vs gcc `bt` with mask `0x800013`; `endbr64` only in the Linux gcc build; 37/45/42/46 instructions; `ex5-answer.md` |
| ch22 ex6 | text-mode stdout: Windows output ends `0d 0a`, `-b` removes it; `ex6_lineendings.py`, `ex6-answer.md` |
| ch22 challenge | `tally`: the Windows build stops at Ctrl-Z (0x1a) and converts CR LF (CRT text mode); Linux 11 bytes sum 666 vs Windows 5 bytes sum 404 on `ab\r\ncd\x1a\nef\n`; `challenge-answer.md` |
| ch22 doc | Microsoft x64 hidden return pointer and by-reference structs; System V eightbyte classification, a 16-byte struct as the 6th integer argument goes to the stack; `doc-answer.md` |
