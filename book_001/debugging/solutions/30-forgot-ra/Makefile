CH30 := ../../../chapters/30-riscv

all: fixed.elf

fixed.o: fixed.S $(CH30)/serial.inc
	llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a -g -I $(CH30) -o $@ fixed.S

fixed.elf: fixed.o $(CH30)/virt.ld
	ld.lld -T $(CH30)/virt.ld -o $@ fixed.o

# Run it: it prints three lines and powers off (exit status 0).
run: fixed.elf
	timeout 3 qemu-system-riscv64 -machine virt -bios none -kernel fixed.elf -nographic -serial stdio -monitor none -display none; echo "exit status $$?"

clean:
	rm -f fixed.o fixed.elf

.PHONY: all run clean
