# The hello boot sector written in C (Transfer section): clang -m16 produces 16-bit code for freestanding programs.
boot_c.bin: boot.c link.ld
	clang -m16 -ffreestanding -fno-pic -fno-stack-protector -Os -c -o boot_c.o boot.c
	ld -m elf_i386 -T link.ld --oformat=binary -o $@ boot_c.o

size: boot_c.bin
	@size boot_c.o; ls -l boot_c.bin | awk '{print "image: " $$5 " bytes"}'
	@echo "--- the code clang made (16-bit)"; objdump -d -M i8086,intel boot_c.o | sed -n '/<_start>/,$$p' | head -40

clean:
	rm -f boot_c.o boot_c.bin

.PHONY: size clean
