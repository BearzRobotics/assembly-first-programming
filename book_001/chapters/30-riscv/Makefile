# Chapter 30: programs for QEMU's RISC-V "virt" machine, with no operating system under them.
#   llvm-mc   assembles RISC-V (-triple=riscv64; -mattr=+m,+a: the multiply/divide and atomic extensions, no compressed code)
#   ld.lld    links them with a linker script (virt.ld puts the program at 0x80000000, where RAM starts)
#   qemu-system-riscv64 -machine virt   runs them; the serial port is our standard input and output
AS := llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a -g -I .
PROGS := hello cmd frames tick div0
QEMU := qemu-system-riscv64 -machine virt -nographic -serial stdio -monitor none -display none

all: $(PROGS:%=%.elf) hello_sbi.elf

%.o: %.S serial.inc
	$(AS) -o $@ $<

%.elf: %.o virt.ld
	ld.lld -T virt.ld -o $@ $<

hello_sbi.elf: hello_sbi.o sbi.ld
	ld.lld -T sbi.ld -o $@ $<

# Run one (it powers the machine off itself). cmd reads standard input:   printf 'help\nquit\n' | make -s run-cmd
run-%: %.elf
	@timeout 30 $(QEMU) -bios none -kernel $<

# The same greeting through the firmware (OpenSBI prints its banner first)
run-sbi: hello_sbi.elf
	@timeout 30 $(QEMU) -bios default -kernel $<

# One instruction of each format, as machine words
encodings: encodings.S
	@llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a -o encodings.o encodings.S && llvm-objdump -d encodings.o | tail -n +4; rm -f encodings.o

# The same program with the compressed (16-bit) instructions allowed: smaller, but the instructions are no longer all 4 bytes
cmd_c.o: cmd.S serial.inc
	llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a,+c -g -I . -o $@ cmd.S
size: cmd.o cmd_c.o
	@echo "cmd.S without and with the C extension:"; llvm-size cmd.o cmd_c.o | awk 'NR > 1 {print $$1, "bytes of code and constants in", $$6}'

# The machine's devices, from QEMU's own description
map:
	@python3 -I dtb.py

# The same two functions compiled for RISC-V and for x86-64 (the files in languages/ are the checked-in output of clang 21.1.8)
compare:
	@clang --target=riscv64 -march=rv64im -O1 -S -o languages/mod.rv64.s languages/mod.c
	@clang --target=x86_64 -O1 -S -masm=intel -fno-asynchronous-unwind-tables -o languages/mod.x86_64.s languages/mod.c
	@echo "wrote languages/mod.rv64.s and languages/mod.x86_64.s"

# Debug on QEMU: LLDB talks to QEMU's gdb stub
debug: hello.elf
	./debug.sh

clean:
	rm -f *.o *.elf languages/*.elf

# Tests: everything runs on QEMU and is compared automatically; the last step checks the prose.
test: all
	python3 -I check_riscv.py
	$(MAKE) -s prose

prose:
	python3 -I ../../../tools/check_prose.py chapters/30-riscv

.PHONY: all run-sbi encodings size map compare debug clean test prose
