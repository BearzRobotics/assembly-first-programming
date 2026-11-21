# Chapter 26: firmware of an invented "ACME" sensor node, three processors in one flash image.
#   avr_fw.c   ATmega328P (AVR, 8 bit)     avr-gcc 15.x (Ubuntu package gcc-avr), run in QEMU's Arduino Uno machine
#   rv_boot.c  RISC-V RV64IM boot loader   clang 21.1.8 + ld.lld, run in QEMU's "virt" machine
#   cm_fw.c    Cortex-M3 (Thumb-2)         clang 21.1.8 + ld.lld, only built (no ARM emulator installed here)
#   mkimage.py glues them, a zlib-compressed configuration, a squashfs file system and 1 KiB of random bytes into out/device.img
# Needs: avr-gcc, clang, ld.lld, llvm-objcopy, mksquashfs (squashfs-tools), qemu-system-avr, qemu-system-riscv64, binwalk.
CL := clang -ffreestanding -nostdlib -Os -fno-asynchronous-unwind-tables -fno-unwind-tables
all: out/avr_fw.elf out/avr_fw.bin out/rv_boot.elf out/rv_boot.bin out/cm_fw.elf out/cm_fw.bin out/device.img out/device2.img out/unknown-1.bin

out/avr_fw.elf: samples/avr_fw.c
	@mkdir -p out && avr-gcc -mmcu=atmega328p -Os -o $@ $<
out/avr_fw.bin: out/avr_fw.elf
	avr-objcopy -O binary $< $@
out/rv_boot.elf: samples/rv_boot.c samples/rv.ld
	@mkdir -p out && $(CL) --target=riscv64 -march=rv64im -mabi=lp64 -mcmodel=medany -c -o out/rv_boot.o $< && ld.lld -T samples/rv.ld -o $@ out/rv_boot.o
out/cm_fw.elf: samples/cm_fw.c samples/cm.ld
	@mkdir -p out && $(CL) --target=thumbv7m-none-eabi -mcpu=cortex-m3 -c -o out/cm_fw.o $< && ld.lld -T samples/cm.ld -o $@ out/cm_fw.o
out/%.bin: out/%.elf
	llvm-objcopy -O binary $< $@
out/device.img: mkimage.py out/rv_boot.bin out/avr_fw.bin out/cm_fw.bin samples/config.txt $(shell find rootfs-src -type f)
	python3 mkimage.py $@
out/device2.img: answer-key/mkimage2.py out/device.img
	python3 answer-key/mkimage2.py $@

# Three raw files with no names, for Exercise 25.1: the Cortex-M, the RISC-V and the AVR firmware, in that order.
out/unknown-1.bin: out/cm_fw.bin out/rv_boot.bin out/avr_fw.bin
	cp out/cm_fw.bin out/unknown-1.bin && cp out/rv_boot.bin out/unknown-2.bin && cp out/avr_fw.bin out/unknown-3.bin

# Boot the image in QEMU: the loader at 0x80000000, the image loaded at 0x80100000 by QEMU's generic loader.
boot: out/rv_boot.elf out/device.img
	@timeout 30 qemu-system-riscv64 -machine virt -nographic -serial stdio -monitor none -display none -bios none -kernel out/rv_boot.elf \
	  -device loader,file=out/device.img,addr=0x80100000 </dev/null

test: all
	python3 -I ../../exercises/solutions/ch26/check_ch26.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/26-firmware-and-embedded-reverse-engineering
prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/26-firmware-and-embedded-reverse-engineering
readme: all
	python3 fill_blocks.py
clean:
	rm -rf out
.PHONY: all boot test prose readme clean
