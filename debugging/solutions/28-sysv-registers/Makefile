CH28 := ../../../chapters/28-uefi

all: fixed.efi

fixed.o: fixed.asm $(CH28)/uefi.inc
	llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -I $(CH28) -o $@ fixed.asm

fixed.efi: fixed.o
	ld -m i386pep --subsystem 10 -e efi_main -o $@ $<

# Run it under QEMU and OVMF and show what the firmware prints:
run: fixed.efi
	python3 -I $(CH28)/qemu_uefi.py fixed.efi

clean:
	rm -f fixed.o fixed.efi

.PHONY: all run clean
