# Chapter 31: the same small function on six instruction sets, one program for ARM64 and two for other ISAs (assembled and
# disassembled only: there is no machine or emulator for them here), Zig calling assembly, and the programs of chapters
# 2, 28, 29 and 30 that the comparison tables are checked against.
ISAS := x86_64 riscv64 aarch64 avr arm mips

all: add3.x86_64.o hello.aarch64 exit7.arm exit7.mips callasm others out/langs.txt

add3.x86_64.o: add3.x86_64.s
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu $< -o $@

hello.aarch64: hello.aarch64.s
	llvm-mc -filetype=obj -triple=aarch64-linux-gnu $< -o $@.o && ld.lld -o $@ $@.o

exit7.arm: exit7.arm.s
	llvm-mc -filetype=obj -triple=armv7-linux-gnueabi -mcpu=cortex-a8 $< -o $@.o && ld.lld -o $@ $@.o -e _start

exit7.mips: exit7.mips.s
	llvm-mc -filetype=obj -triple=mips-linux-gnu $< -o $@.o && ld.lld -o $@ $@.o -e __start

callasm: callasm.zig add3.x86_64.o
	zig build-exe callasm.zig add3.x86_64.o -femit-bin=callasm

# The language checks (C, Rust, Zig), run once; the README's pinned blocks read this file.
LANGDIR := ../../../reference/language-checks
out/langs.txt: $(LANGDIR)/ch31.mk $(wildcard $(LANGDIR)/ch31_*)
	@mkdir -p out
	@$(MAKE) -s -C $(LANGDIR) -f ch31.mk ch31 > out/langs.txt 2>&1

# The programs of the earlier chapters that the tables quote (built in their own directories).
others:
	@$(MAKE) -s -C ../02-first-executable hello
	@$(MAKE) -s -C ../28-uefi hello.efi
	@$(MAKE) -s -C ../29-arduino hello.elf
	@$(MAKE) -s -C ../30-riscv hello.elf

test: all
	python3 -I check_where.py
	@$(MAKE) -s prose

prose: all
	@python3 -I ../../../tools/check_prose.py chapters/31-where-next

clean:
	rm -f *.o *.bin hello.aarch64 exit7.arm exit7.mips callasm callasm.o
	rm -rf out
	@$(MAKE) -s -C ../02-first-executable clean
	@$(MAKE) -s -C ../28-uefi clean
	@$(MAKE) -s -C ../29-arduino clean
	@$(MAKE) -s -C ../30-riscv clean
	@$(MAKE) -s -f ../../../reference/language-checks/ch31.mk -C ../../../reference/language-checks clean-ch31

.PHONY: all others test prose clean
