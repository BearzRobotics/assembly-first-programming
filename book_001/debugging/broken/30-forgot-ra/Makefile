CH30 := ../../../chapters/30-riscv

all: broken.elf

broken.o: broken.S $(CH30)/serial.inc
	llvm-mc -filetype=obj -triple=riscv64 -mattr=+m,+a -g -I $(CH30) -o $@ broken.S

broken.elf: broken.o $(CH30)/virt.ld
	ld.lld -T $(CH30)/virt.ld -o $@ broken.o

# Run it. It never powers off, so this stops it after 3 seconds (the exit status is then 124).
run: broken.elf
	timeout 3 qemu-system-riscv64 -machine virt -bios none -kernel broken.elf -nographic -serial stdio -monitor none -display none; echo "exit status $$?"

clean:
	rm -f broken.o broken.elf

.PHONY: all run clean
