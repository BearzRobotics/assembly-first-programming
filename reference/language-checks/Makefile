# language-checks: every claim in the book's "Transfer" sections about C, Rust, Zig, and Python is rerun from here.
# `make` runs all checks (output goes to the terminal); `make results` also saves it, with tool versions, in results.txt.
# Everything is built in ./out/ (not tracked by git); `make clean` removes it (the Rust `rand` build is large).
# Needs: gcc, rustc (edition 2024), zig, python3, strace, cargo (with network access, for the `rand` crate).
#
# (Recipe lines start with ">" instead of a TAB: see .RECIPEPREFIX in the GNU Make manual.)
.RECIPEPREFIX = >
SHELL := /bin/bash
OUT := out
RUSTC := rustc --edition 2024
ASM := -S -masm=intel -fno-asynchronous-unwind-tables

.PHONY: all results clean versions ch01 ch02 ch03 ch04 ch05 ch06 ch07 ch08 ch09 ch10 ch11 ch12 ch13 ch14 ch15 ch16 ch17 ch18 ch19 ch20 ch21 ch22 ch23 ch25 ch26 ch28 ch31
all: ch01 ch02 ch03 ch04 ch05 ch06 ch07 ch08 ch09 ch10 ch11 ch12 ch13 ch14 ch15 ch16 ch17 ch18 ch19 ch20 ch21 ch22 ch23 ch25 ch26 ch28 ch31

# ---- Chapter 1: an interpreter is itself a machine-code program
ch01:
> @echo "######## ch01: what is python3 itself?"
> @file -L "$$(command -v python3)" | cut -c1-110

out:
> mkdir -p out

versions:
> @echo "gcc:    $$(gcc --version | head -1)"; echo "rustc:  $$(rustc --version)"; echo "cargo:  $$(cargo --version)"; echo "zig:    $$(zig version)"; echo "python: $$(python3 --version)"; echo "glibc:  $$(ldd --version | head -1)"; echo "strace: $$(strace -V | head -1)"

results: | out
> @{ echo "language-checks results, generated $$(date -I)"; $(MAKE) -s versions; echo; $(MAKE) -s all 2>&1; } > results.txt; echo "wrote results.txt"

clean:
> rm -rf out

# ---- Chapter 2: does each language's print end in a write-family system call?
ch02: | out
> @echo "######## ch02: the system call behind a hello-world print"
> @gcc -O0 -o out/ch02_c ch02_hello.c && $(RUSTC) -o out/ch02_rs ch02_hello.rs 2>&1 | head -2; zig build-exe ch02_hello.zig -femit-bin=out/ch02_zig 2>&1 | head -2
> @for p in "python3 ch02_hello.py" "out/ch02_c" "out/ch02_rs" "out/ch02_zig"; do printf "%-24s" "$$p"; strace -e trace=write,writev -o out/st.txt $$p >/dev/null 2>&1; grep -E '^(write|writev)' out/st.txt | head -1 | cut -c1-72; done

# ---- Chapter 3: bytes, wrapping, and overflow
ch03: | out
> @echo "######## ch03: signed/unsigned char, and overflow in C, Python, Rust, Zig"
> @gcc -O0 -o out/ch03_chars ch03_chars.c && out/ch03_chars | head -2
> @gcc -O0 -o out/ch03_sov ch03_signed_overflow.c && echo "C, plain build:          $$(out/ch03_sov)"
> @gcc -O0 -fwrapv -o out/ch03_sov_w ch03_signed_overflow.c && echo "C, -fwrapv:              $$(out/ch03_sov_w)"
> @gcc -O0 -fsanitize=undefined -o out/ch03_sov_ub ch03_signed_overflow.c && echo "C, -fsanitize=undefined: $$(out/ch03_sov_ub 2>&1 | head -1 | cut -c1-120)"
> @python3 ch03_bigint.py
> @$(RUSTC) -o out/ch03_rs_debug ch03_overflow.rs 2>&1 | head -2; $(RUSTC) -O -o out/ch03_rs_release ch03_overflow.rs 2>&1 | head -2
> @echo "--- Rust, debug build:"; out/ch03_rs_debug 2>&1 | grep -E 'wrapping|checked|attempt|x \+' | cut -c1-90
> @echo "--- Rust, release build (-O):"; out/ch03_rs_release 2>&1 | head -3
> @zig build-exe ch03_overflow.zig -femit-bin=out/ch03_zig 2>&1 | head -3; echo "--- Zig, default (Debug) build:"; out/ch03_zig 2>&1 | grep -E 'wrapping|panic' | cut -c1-90

# ---- Chapter 4: integer division by zero
ch04: | out
> @echo "######## ch04: integer division by zero (the zero is a run-time value)"
> @gcc -O0 -o out/ch04_c ch04_divzero.c; out/ch04_c >/dev/null 2>&1; echo "C:      exit status $$? (128 + signal 8, SIGFPE)"
> @echo -n "Python: "; python3 ch04_divzero.py 2>&1 | tail -1
> @$(RUSTC) -o out/ch04_rs ch04_divzero.rs 2>&1 | head -2; echo -n "Rust:   "; out/ch04_rs 2>&1 | grep -E 'panicked|divide' | tr '\n' ' '; echo
> @zig build-exe ch04_divzero.zig -femit-bin=out/ch04_zig 2>&1 | head -3; echo -n "Zig:    "; out/ch04_zig 2>&1 | head -1 | cut -c1-80
> @echo "--- the C compiler's instructions:"; gcc -O0 $(ASM) -o - ch04_divzero.c | grep -E 'idiv|cdq' | sed 's/^\s*/   /'

# ---- Chapter 5: comparing signed with unsigned
ch05: | out
> @echo "######## ch05: int -1 against unsigned 1"
> @gcc -O0 -Wall -Wextra -o out/ch05_c ch05_compare.c 2>&1 | grep warning | cut -c1-110; out/ch05_c
> @echo "--- the instruction GCC chose (-O2):"; gcc -O2 $(ASM) -o - ch05_compare_asm.c | grep -E '^lt_|set[a-z]+' | sed 's/^\s*/   /'
> @python3 ch05_compare.py
> @echo "--- Rust (expected to fail to compile):"; $(RUSTC) -o out/ch05_rs ch05_compare.rs 2>&1 | grep -E '^error' | head -2; true
> @zig build-exe ch05_compare.zig -femit-bin=out/ch05_zig 2>&1 | grep error | head -2; echo -n "Zig: "; out/ch05_zig 2>&1 | head -1

# ---- Chapter 6: loops
ch06: | out
> @echo "######## ch06: a C for loop at -O0 (labels and instructions)"
> @gcc -O0 $(ASM) -fno-pie -o - ch06_forloop.c | awk '/^sum:/,/^[[:space:]]*ret/' | grep -v '^[[:space:]]*\.[a-z]' | sed 's/^\s*/   /'
> @echo "--- C while(1) at -O2:"; gcc -O2 $(ASM) -o - ch06_spin.c | grep -E '^spin:|^\.L[0-9]+:|jmp' | sed 's/^\s*/   /'
> @echo "--- Rust loop {} at opt-level=2:"; $(RUSTC) --crate-type=lib -C opt-level=2 -C panic=abort --emit=asm -C llvm-args=-x86-asm-syntax=intel -o out/ch06_spin.s ch06_spin.rs 2>&1 | head -2; awk '/^spin:/,/jmp/' out/ch06_spin.s | grep -v '^[[:space:]]*\.[a-z]' | sed 's/^\s*/   /'
> @echo "--- Python bytecode:"; python3 ch06_forloop.py | grep -E 'GET_ITER|FOR_ITER|JUMP_BACKWARD|END_FOR' | sed 's/^\s*/   /'

# ---- Chapter 7: arrays and bounds
ch07: | out
> @echo "######## ch07: a[i], bounds checks, and Python lists"
> @gcc -O0 -o out/ch07_idx ch07_index.c && out/ch07_idx
> @echo "--- a[i] for 4-byte ints at -O2:"; gcc -O2 $(ASM) -o - ch07_get.c | grep -E '^get:|mov|ret' | sed 's/^\s*/   /'
> @$(RUSTC) -o out/ch07_rs ch07_bounds.rs 2>&1 | head -2; echo -n "Rust:   "; out/ch07_rs 2>&1 | grep 'index out' | head -1
> @echo -n "Python: "; python3 ch07_bounds.py 2>&1 | tail -1
> @zig build-exe ch07_bounds.zig -femit-bin=out/ch07_zig 2>&1 | head -3; echo -n "Zig:    "; out/ch07_zig 2>&1 | head -1 | cut -c1-90
> @echo "--- the bounds check Rust compiled in:"; $(RUSTC) --crate-type=lib -C opt-level=2 -C panic=abort --emit=asm -C llvm-args=-x86-asm-syntax=intel -o out/ch07_chk.s ch07_boundscheck.rs 2>&1 | head -2; awk '/^get:/,/ret/' out/ch07_chk.s | grep -vE '^\s*\.' | sed 's/^\s*/   /' | head -6
> @python3 ch07_listsize.py

# ---- Chapter 8: bytes versus characters
ch08: | out
> @echo "######## ch08: the length of the string naive cafe euro-5 (with accents)"
> @gcc -o out/ch08_c ch08_len.c && out/ch08_c
> @$(RUSTC) -o out/ch08_rs ch08_len.rs 2>&1 | head -2; out/ch08_rs
> @python3 ch08_len.py
> @zig build-exe ch08_len.zig -femit-bin=out/ch08_zig 2>&1 | head -3; out/ch08_zig 2>&1 | head -1

# ---- Chapter 9: tail calls and stack traces
ch09: | out
> @echo "######## ch09: tail call (g calls f as its last act), at -O2 and -O0"
> @gcc -O2 $(ASM) -o - ch09_tail.c | grep -E '^g:|jmp|call' | sed 's/^\s*/   /'; echo "   (-O0:)"; gcc -O0 $(ASM) -o - ch09_tail.c | grep -E 'jmp|call' | sed 's/^\s*/   /'
> @$(RUSTC) -C opt-level=0 -C debuginfo=1 -o out/ch09_rs ch09_backtrace.rs 2>&1 | head -2; echo "--- Rust backtrace (RUST_BACKTRACE=1):"; RUST_BACKTRACE=1 out/ch09_rs 2>&1 | grep -E 'ch09_backtrace::|panicked' | sed 's/^\s*/   /' | head -6
> @python3 ch09_frames.py
> @echo "--- infinite recursion: what happens when the stack runs out?"
> @gcc -O0 -o out/ch09_rec_c ch09_recursion.c 2>&1 | head -2; out/ch09_rec_c >/dev/null 2>&1; echo "C:      exit status $$? (128 + signal 11 = 139 is SIGSEGV)"
> @$(RUSTC) -o out/ch09_rec_rs ch09_recursion.rs 2>&1 | grep -E '^error' | head -2; out/ch09_rec_rs 2>&1 | grep -E 'overflow' | head -1 | cut -c1-90; out/ch09_rec_rs >/dev/null 2>&1; echo "Rust:   exit status $$? (128 + signal 6 = 134 is SIGABRT)"
> @echo -n "Python: "; python3 ch09_recursion.py 2>&1 | tail -1 | cut -c1-90

# ---- Chapter 10: reading and converting input
ch10: | out
> @echo "######## ch10: gets, scanf, parse, read_line"
> @for std in c99 c11 c17; do printf "gcc -std=%s: " $$std; gcc -std=$$std -o out/ch10_gets_$$std ch10_gets.c 2>&1 | grep -E 'error|warning' | head -1 | cut -c1-100; [ -f out/ch10_gets_$$std ] || echo "   (no executable produced)"; done
> @gcc -o out/ch10_scan ch10_scanf.c && echo 42 | out/ch10_scan && echo abc | out/ch10_scan
> @$(RUSTC) -o out/ch10_rs_parse ch10_parse.rs 2>&1 | head -2; out/ch10_rs_parse
> @python3 ch10_parse.py
> @$(RUSTC) -o out/ch10_rs_rl ch10_readline.rs 2>&1 | head -2; python3 -c "print('x'*5000)" | out/ch10_rs_rl; echo hi | out/ch10_rs_rl

# ---- Chapter 11: seeds
ch11: | out
> @echo "######## ch11: a fixed seed makes a run repeatable (seed 12345, run twice)"
> @python3 ch11_seed.py; python3 ch11_seed.py
> @gcc -o out/ch11_c ch11_rand.c && out/ch11_c && out/ch11_c
> @gcc -o out/ch11_au ch11_arc4random.c 2>&1 | head -2; out/ch11_au
> @zig build-exe ch11_seed.zig -femit-bin=out/ch11_zig 2>&1 | head -3; out/ch11_zig 2>&1; out/ch11_zig 2>&1
> @cd ch11_rust_rand && CARGO_TARGET_DIR=../out/cargo-target cargo build -q 2>&1 | grep -E '^(error|warning)' | head -3; ../out/cargo-target/debug/randtest; ../out/cargo-target/debug/randtest; grep -E '^rand' Cargo.toml

# ---- Chapter 12: record layout
ch12: | out
> @echo "######## ch12: the Chapter 12 records in Rust, Zig, and Python (C: 16, 12, and 52 bytes)"
> @$(RUSTC) -o out/ch12_rs ch12_layout.rs 2>&1 | grep -E '^error' | head -2; out/ch12_rs | fold -w 118 -s
> @zig build-exe ch12_layout.zig -femit-bin=out/ch12_zig 2>&1 | head -3; out/ch12_zig 2>&1 | fold -w 118 -s
> @python3 ch12_objfields.py

# ---- Chapter 13: library sorts and searches, with comparisons counted
ch13: | out
> @echo "######## ch13: sort 1000 pseudo-random numbers, binary-search 1000000 sorted numbers (comparisons counted)"
> @gcc -O0 -o out/ch13_c ch13_sortsearch.c && out/ch13_c
> @$(RUSTC) -o out/ch13_rs ch13_sortsearch.rs 2>&1 | grep -E '^error' | head -2; out/ch13_rs
> @python3 ch13_sortsearch.py
> @zig build-exe ch13_sortsearch.zig -femit-bin=out/ch13_zig 2>&1 | head -3; out/ch13_zig 2>&1

# ---- Chapter 14: dynamic memory
ch14: | out
> @echo "######## ch14: which system calls does each language's allocator make?"
> @gcc -O0 -o out/ch14_c ch14_alloc.c && strace -e trace=brk,mmap,munmap,write -o out/ch14.st out/ch14_c >/dev/null 2>&1; echo "C: brk calls in the whole run: $$(grep -c '^brk' out/ch14.st)"; awk '/== malloc\(100\)/,0' out/ch14.st | grep -E '^(write|mmap|munmap|brk)' | grep -v 'write(1' | cut -c1-100 | sed 's/^/   /'
> @echo "--- C use after free: plain build, then -fsanitize=address"
> @gcc -g -o out/ch14_uaf ch14_uaf.c && out/ch14_uaf; gcc -g -fsanitize=address -o out/ch14_uaf_asan ch14_uaf.c && out/ch14_uaf_asan 2>&1 | grep -E 'ERROR|READ of' | cut -c1-70
> @$(RUSTC) -o out/ch14_rs ch14_vec.rs 2>&1 | grep -E '^error' | head -2; out/ch14_rs
> @echo "--- Rust, holding a reference into a Vec while pushing (expected to fail to compile):"; $(RUSTC) -o out/ch14_stale ch14_stale.rs 2>&1 | grep -E '^error' | head -1
> @python3 ch14_growth.py
> @zig build-exe ch14_alloc.zig -femit-bin=out/ch14_zig 2>&1 | head -3; out/ch14_zig 2>&1
> @zig build-exe ch14_pagealloc.zig -femit-bin=out/ch14_page 2>&1 | head -3; echo "--- Zig page_allocator: alloc 100 bytes, then free:"; strace -e trace=mmap,munmap,write,writev -o out/ch14z.st out/ch14_page >/dev/null 2>&1; awk '/== alloc/,0' out/ch14z.st | grep -E '^(writev|mmap|munmap)' | cut -c1-100 | sed 's/^/   /'
> @zig build-exe ch14_leak.zig -femit-bin=out/ch14_leak 2>&1 | head -3; out/ch14_leak 2>&1 | grep -E 'leaked|reported' | cut -c1-60

# ---- Chapter 15: stacks, queues, dynamic arrays, and linked lists in four languages
ch15: | out
> @echo "######## ch15: how do other languages offer these structures?"
> @gcc -O0 -o out/ch15_c ch15_queue.c && out/ch15_c
> @$(RUSTC) -O -o out/ch15_rs ch15_structures.rs 2>&1 | grep -E '^error' | head -2; out/ch15_rs
> @zig build-exe ch15_structures.zig -femit-bin=out/ch15_zig 2>&1 | head -3; out/ch15_zig 2>&1
> @python3 -I ch15_structures.py

# ---- Chapter 16: an array of structures against a structure of arrays, in C, Rust, Zig, and Python
ch16: | out
> @echo "######## ch16: the same total over a list of structs and over one column"
> @gcc -O2 -o out/ch16_c ch16_soa.c && out/ch16_c
> @gcc -O0 -o out/ch16_c0 ch16_soa.c && echo "(the same C program built with -O0, no optimization:)" && out/ch16_c0 | tail -2
> @$(RUSTC) -O -o out/ch16_rs ch16_soa.rs 2>&1 | grep -E '^error' | head -2; out/ch16_rs
> @zig build-exe ch16_soa.zig -O ReleaseFast -femit-bin=out/ch16_zig 2>&1 | head -3; out/ch16_zig 2>&1
> @python3 -I ch16_soa.py

# ---- Chapter 21: files in four languages, and the system calls underneath
ch21: | out
> @echo "######## ch21: files in other languages, and the system calls they make"
> @gcc -O0 -o out/ch21_c ch21_files.c && strace -e trace=openat,read,write,close -o out/ch21_c.st out/ch21_c; echo "--- C, system calls on /tmp/ch21_c.txt (written with 10000 fputc calls, read with 10000 fgetc calls):"; grep -E 'ch21_c.txt|^(read|write)\(3, "[a-z]' out/ch21_c.st | cut -c1-90 | sed 's/^/   /'
> @$(RUSTC) -O -o out/ch21_rs ch21_files.rs 2>&1 | grep -E '^error' | head -2; strace -e trace=openat,read,write,rename -o out/ch21_rs.st out/ch21_rs; echo "--- Rust, system calls on the file:"; grep -E 'ch21_rs|^(read|write)\(3, "[a-z]' out/ch21_rs.st | cut -c1-100 | sed 's/^/   /'
> @strace -e trace=openat,fsync,rename -o out/ch21_py.st python3 -I ch21_files.py; echo "--- Python, system calls:"; grep -E 'ch21_py|fsync|rename' out/ch21_py.st | cut -c1-100 | sed 's/^/   /'
> @zig build-exe ch21_files.zig -femit-bin=out/ch21_zig 2>&1 | head -3; out/ch21_zig 2>&1

# ---- Chapter 22: what each language's tools say about the same bugs
ch22: | out
> @echo "######## ch22: how do other languages report an assertion failure, an out-of-bounds index, and a crash?"
> @gcc -g -fsanitize=address,undefined -o out/ch22_c ch22_bugs.c && echo "--- C, assert:" && (out/ch22_c 2>&1 | head -1 | cut -c1-110); echo "--- C, AddressSanitizer on table[3] = 99:"; out/ch22_c 1 2>&1 | grep -E 'ERROR|WRITE of|located in|SUMMARY' | cut -c1-110 | sed 's/^/   /'
> @$(RUSTC) -C debuginfo=1 -o out/ch22_rs ch22_bugs.rs 2>&1 | grep -E '^error' | head -2; echo "--- Rust (debug build), index out of bounds / overflow / backtrace / debug_assert:"; out/ch22_rs 0 2>&1 | sed -n 2,3p; out/ch22_rs 1 2>&1 | sed -n 2,3p; RUST_BACKTRACE=1 out/ch22_rs 0 2>&1 | grep -E 'stack backtrace|ch22_bugs::main' | head -2; out/ch22_rs 2 2>&1 | sed -n 2,3p
> @echo "--- Python, IndexError traceback, then faulthandler on a real SIGSEGV:"; python3 -I ch22_bugs.py 2>&1 | tail -4; python3 -X faulthandler ch22_bugs.py 1 2>&1 | head -4
> @zig build-exe ch22_bugs.zig -femit-bin=out/ch22_zig 2>&1 | head -3; echo "--- Zig (Debug build):"; out/ch22_zig 2>&1 | head -3 | cut -c1-120

# ---- Chapter 23: documentation that lives next to the code, and is tested
ch23: | out
> @echo "######## ch23: how do other languages attach documentation to code?"
> @python3 -I ch23_docs.py | sed 's/^/   /' | head -8; echo "--- Python doctest (the example inside the docstring is run):"; python3 -m doctest -v ch23_docs.py 2>&1 | tail -3 | sed 's/^/   /'
> @rm -rf out/rdoc && mkdir -p out/rdoc && rustdoc --edition 2024 --crate-name ch23_docs -o out/rdoc ch23_docs.rs 2>&1 | head -2; echo "--- Rust: rustdoc wrote HTML with the doc comment in it:"; ls out/rdoc/ch23_docs | head -3 | sed 's/^/   /'; grep -o 'Return <code>balance + amount</code>' out/rdoc/ch23_docs/fn.deposit.html | head -1 | sed 's/^/   found: /'
> @$(RUSTC) --crate-type lib --crate-name ch23_docs -o out/libch18_docs.rlib ch23_docs.rs && rustdoc --edition 2024 --test --crate-name ch23_docs --extern ch23_docs=out/libch18_docs.rlib -L out ch23_docs.rs 2>&1 | grep -E '^test ' | sed 's/^/   /'
> @(cd out && zig build-lib ../ch23_docs.zig -femit-docs -femit-bin=ch23_zig.a 2>&1 | head -2); echo "--- Zig: -femit-docs wrote:"; ls out/docs | tr '\n' ' '; echo; zig test ch23_docs.zig 2>&1 | tail -1 | sed 's/^/   /'
> @echo "--- C: the documentation is a manual page plus the header:"; man -w 3 fopen; grep -n 'extern FILE \*fopen' /usr/include/stdio.h | cut -c1-80

# ---- Chapter 25: the same assembly functions (mathlib.asm) called from Rust, Zig, and Python
ch25: | out
> @echo "######## ch25: can other languages call the same assembly functions?"
> @llvm-mc -filetype=obj -triple=x86_64-linux-gnu -o $(OUT)/mathlib.o ../../book_001/chapters/25-c-ffi/mathlib.asm
> @echo "--- Rust (extern \"C\" block, #[repr(C)] struct):"; $(RUSTC) -C opt-level=2 -C link-arg=$(OUT)/mathlib.o -o $(OUT)/ch25_rs ch25_call.rs && $(OUT)/ch25_rs | sed 's/^/   /'
> @echo "--- Zig (extern fn, extern struct):"; zig build-exe ch25_call.zig $(OUT)/mathlib.o -lc -femit-bin=$(OUT)/ch25_zig && $(OUT)/ch25_zig 2>&1 | sed 's/^/   /'
> @echo "--- Python (ctypes; the declarations are the contract):"; clang -shared -o $(OUT)/libmath.so $(OUT)/mathlib.o && python3 -I ch25_call.py $(OUT)/libmath.so | sed 's/^/   /'

# ---- Chapter 26: what does each language do when standard output cannot be written?
ch26: | out
> @echo "######## ch26: what do the languages do when printing fails (/dev/full) or the reader goes away (| head -c 0)?"
> @gcc -o $(OUT)/w_c ch26_write.c && $(RUSTC) -o $(OUT)/w_rs ch26_write.rs && zig build-exe ch26_write.zig -femit-bin=$(OUT)/w_zig 2>&1 | head -3
> @for p in "$(OUT)/w_c" "$(OUT)/w_rs" "$(OUT)/w_zig" "python3 -I ch26_write.py"; do $$p > /dev/full 2>/dev/null; full=$$?; bash -c "for i in 1 2 3; do $$p; done 2>/dev/null | head -c 0; exit \$${PIPESTATUS[0]}"; pipe=$$?; printf '   %-28s /dev/full: status %-4s reader gone: status %s\n' "$$p" "$$full" "$$pipe"; done

# ---- Chapters 17-20: the Common Data Structures. Each chapter keeps its rules in its own standalone file (ch17.mk ...),
# because the chapter's own `make test` runs them that way; from here we just delegate.
ch17 ch18 ch19 ch20 ch28 ch31:
> @$(MAKE) -s -f $@.mk $@
