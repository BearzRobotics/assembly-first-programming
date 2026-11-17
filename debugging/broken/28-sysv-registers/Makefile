CH28 := ../../../chapters/28-uefi

all: broken.efi

broken.o: broken.asm 
	llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -I $(CH28) -o $@ broken.asm

broken.efi: broken.o
	ld -m i386pep --subsystem 10 -e efi_main -o $@ $<

# Run it under QEMU and OVMF and show what the firmware prints:
run: broken.efi
	python3 -I $(CH28)/qemu_uefi.py broken.efi

clean:
	rm -f broken.o broken.efi

.PHONY: all run clean
