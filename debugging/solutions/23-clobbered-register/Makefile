CH22 := ../../../chapters/23-bios

all: boot_modifier.bin

boot_modifier.o: boot_modifier.asm $(CH22)/real16.inc
	llvm-mc -filetype=obj -triple=i386-unknown-none -g -I $(CH22) -o $@ boot_modifier.asm

boot_modifier.bin: boot_modifier.o
	ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o $@ $<

# Run it in a window (close the window to leave): type a score and press Enter.
run: boot_modifier.bin
	qemu-system-x86_64 -drive format=raw,file=boot_modifier.bin,snapshot=on

clean:
	rm -f boot_modifier.o boot_modifier.bin

.PHONY: all run clean
