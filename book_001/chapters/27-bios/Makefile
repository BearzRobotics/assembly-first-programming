# Chapter 27: programs that boot with no operating system. Each is a flat 512-byte image (or two sectors) run by QEMU.
#   llvm-mc          assembles 16-bit code (.code16, Intel syntax); the object is ELF for a 32-bit target
#   ld -Ttext=0x7C00 puts the code at the address where the BIOS will load it; --oformat=binary writes the bytes only
AS := llvm-mc -filetype=obj -triple=i386-unknown-none -g
BOOT := hello_boot boot_modifier segments

all: $(BOOT:%=%.bin) disk.img

%.o: %.asm real16.inc
	$(AS) -o $@ $<

%.bin: %.o
	ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o $@ $<

stage2.bin: stage2.o
	ld -m elf_i386 -Ttext=0x7E00 --oformat=binary -o $@ $<

disk.img: stage1.bin stage2.bin
	cat stage1.bin stage2.bin > $@

# Run one of them in a window:  make run-boot_modifier   (close the window to leave)
run-%: %.bin
	qemu-system-x86_64 -drive format=raw,file=$<,snapshot=on

run-disk: disk.img
	qemu-system-x86_64 -drive format=raw,file=disk.img,snapshot=on

# Look inside: the bytes, and the real-mode disassembly.
show: boot_modifier.bin
	@echo "--- last bytes of the sector"; xxd boot_modifier.bin | tail -2
	@echo "--- disassembly (GNU objdump understands 16-bit code; llvm-objdump has no i8086 mode)"
	@objdump -d -M i8086,intel boot_modifier.o | sed -n '/<_start>/,/<print>/p' | head -24

# The same kind of instructions from a Linux program: all three die with SIGSEGV (status 139 in a shell).
priv%: privileged.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g --defsym WHICH=$* -o $@.o privileged.asm
	ld -o $@ $@.o

clean:
	rm -f *.o *.bin disk.img priv1 priv2 priv3
	$(MAKE) -s -C c clean

test: all
	@python3 -I check_bios.py
	@$(MAKE) --no-print-directory prose
.PHONY: all clean show test run-disk
.PRECIOUS: %.o

# The prose tests: the build output, byte dumps, disassembly and exit statuses quoted in README.md are checked here
# (tools/check_prose.py). What the programs show on the emulated screen is checked by check_bios.py, which drives QEMU.
prose: all
	@python3 -I ../../../tools/check_prose.py chapters/27-bios

.PHONY: prose
