# Chapter 28: UEFI applications. Each program is assembled with llvm-mc for the Windows (COFF) object format, because a UEFI
# application is a PE32+ file, and linked with GNU ld's PE emulation:
#   llvm-mc -triple=x86_64-pc-windows-msvc   assembles Intel syntax, writes a COFF object (sections .text, .data, .rdata, .bss)
#   ld -m i386pep --subsystem 10 -e efi_main  links a PE32+ file; subsystem 10 is "EFI application"; the entry point is efi_main
# qemu_uefi.py runs them under QEMU with the OVMF firmware (needs the package `ovmf` and `qemu-system-x86`).
AS := llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc
LD := ld -m i386pep --subsystem 10 -e efi_main
PROGS := hello info modifier modifier_bug
OVMF_CODE := /usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS := /usr/share/OVMF/OVMF_VARS_4M.fd

all: $(PROGS:%=%.efi)

# The control build: the same program with one planted bug (the boundary at 12 is wrong); check_uefi.py shows that the tests catch it.
modifier_bug.o: modifier.asm uefi.inc
	$(AS) --defsym MODBUG=1 -o $@ modifier.asm

%.o: %.asm uefi.inc
	$(AS) -o $@ $<

%.efi: %.o
	$(LD) -o $@ $<

# Run one in a terminal (the firmware's console is the serial port):   make run-modifier     (Ctrl-A then X leaves QEMU)
run-%: %.efi
	rm -rf esp-$*; mkdir -p esp-$*/EFI/BOOT; cp $< esp-$*/EFI/BOOT/BOOTX64.EFI; cp $(OVMF_VARS) vars-$*.fd
	qemu-system-x86_64 -machine q35 -m 256 -enable-kvm \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) -drive if=pflash,format=raw,file=vars-$*.fd \
	  -drive file=fat:rw:esp-$*,format=raw -nographic -net none -no-reboot

# Look inside the file: the PE headers and sections.
show: hello.efi
	@objdump -p hello.efi | grep -E '^(Magic|AddressOfEntryPoint|ImageBase|SectionAlignment|FileAlignment|SizeOfImage|SizeOfHeaders|Subsystem)'
	@objdump -h hello.efi | sed -n '/^Idx/,$$p'

clean:
	rm -f *.o *.efi vars-*.fd
	rm -rf esp-* out

test: all
	@python3 -I check_uefi.py
	@$(MAKE) --no-print-directory prose

.PHONY: all clean show test prose
.PRECIOUS: %.o

# The prose tests: the output, headers and numbers quoted in README.md are checked (tools/check_prose.py).
prose: all
	@python3 -I ../../../tools/check_prose.py chapters/28-uefi; r=$$?; $(MAKE) -s -C ../../debugging/broken/28-sysv-registers clean; $(MAKE) -s -C ../../debugging/solutions/28-sysv-registers clean; $(MAKE) -s -C ../../../reference/language-checks -f ch28.mk clean-ch28 >/dev/null 2>&1; exit $$r
