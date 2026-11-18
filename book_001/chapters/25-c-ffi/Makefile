# Chapter 25: assembly that talks to the C library, and C that talks to assembly.
# The programs have a main(), not a _start, so they are linked by the C compiler driver (clang), which adds the C
# runtime start-up code (crt1.o), the C library (-lc), and the dynamic loader information. gcc works the same way.
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
CC := clang
CFLAGS := -Wall -Wextra -g

ASMPROGS := hello_puts printf_demo printf_noal printf_many args readname scan_demo timefmt qsort_demo fileio
all: $(ASMPROGS) use_mathlib test_abi ose_from_c

$(ASMPROGS): %: %.o
	$(CC) -o $@ $<

%.o: %.asm
	$(LLMC) -o $@ $<

io.o: $(LIB)/io.asm $(LIB)/io_functions.inc
	$(LLMC) -o $@ $(LIB)/io.asm

random.o: $(LIB)/random.asm $(LIB)/random_functions.inc
	$(LLMC) -o $@ $(LIB)/random.asm

use_mathlib: use_mathlib.c mathlib.h mathlib.o
	$(CC) $(CFLAGS) -o $@ use_mathlib.c mathlib.o

test_abi: test_abi.c mathlib.h mathlib.o abi_check.o bad_count.o
	$(CC) $(CFLAGS) -O2 -o $@ test_abi.c mathlib.o abi_check.o bad_count.o

ose_from_c: ose_from_c.c io.o random.o
	$(CC) $(CFLAGS) -o $@ ose_from_c.c io.o random.o

# Alignment: the same printf call with the stack aligned and not.
misalign_ok.o: misalign.asm
	$(LLMC) --defsym PAD=8 -o $@ misalign.asm
misalign_bad.o: misalign.asm
	$(LLMC) --defsym PAD=0 -o $@ misalign.asm
misalign_ok: misalign_ok.o
	$(CC) -o $@ $<
misalign_bad: misalign_bad.o
	$(CC) -o $@ $<

# What the compiler writes: AT&T and Intel syntax, unoptimized and optimized (see the chapter).
asm:
	$(MAKE) -C compiler

# Optional bonus: the linker's map file, and the assembler's listing with encodings.
map: hello_puts.o
	$(CC) -Wl,-Map=hello_puts.map -o hello_puts hello_puts.o
	@grep -n -A1 ' hello_puts.o$$' hello_puts.map | grep -v debug
listing:
	llvm-mc -triple=x86_64-linux-gnu --show-encoding -output-asm-variant=1 hello_puts.asm | sed -n '/^main:/,$$p'

clean:
	rm -f $(ASMPROGS) use_mathlib test_abi ose_from_c misalign_ok misalign_bad *.o *.map fileio.out
	$(MAKE) -C compiler clean
	$(MAKE) -C windows clean

.PHONY: all asm map listing clean

test: all misalign_ok misalign_bad
	@python3 -I check_ffi.py
	@echo "pass  (see check_ffi.py)"
	@$(MAKE) --no-print-directory prose
.PHONY: test

# The prose tests: outputs quoted in README.md are checked against the programs (tools/check_prose.py).
# (The ltrace blocks and the Windows section are not pinned: ltrace may be missing, and the Windows build needs lld.)
prose: all misalign_ok misalign_bad
	@python3 -I ../../../tools/check_prose.py chapters/25-c-ffi

.PHONY: prose
