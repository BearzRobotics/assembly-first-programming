# Chapter 3: Identifying an Executable. Every sample is built from the sources in samples/ into out/.
# The pinned output of the chapter was produced with GCC 15.2.0, UPX 4.2.4, LLVM 21.1.8 and binutils 2.46 (Ubuntu 26.04).
CC      := gcc
LLMC    := llvm-mc -filetype=obj
WIN     := ../../../book_001/chapters/25-c-ffi/windows

SAMPLES := out/hello_pie out/hello_nopie out/hello_stripped out/hello_static out/libgreet.so out/hello_upx \
           out/hello.exe out/Hello.class out/macho_header.bin out/tiny_riscv out/tiny_avr \
           out/notes.txt out/noise.bin out/script.sh out/invoice.pdf out/mystery_a out/mystery_b out/mystery_c

all: $(SAMPLES)

out:
	mkdir -p out

out/hello_pie: samples/hello.c | out
	$(CC) -o $@ $<
out/hello_nopie: samples/hello.c | out
	$(CC) -no-pie -o $@ $<
out/hello_stripped: samples/hello.c | out
	$(CC) -s -o $@ $<
out/hello_static: samples/hello.c | out
	$(CC) -static -o $@ $<
out/libgreet.so: samples/greet.c | out
	$(CC) -shared -fPIC -o $@ $<
out/hello_upx: out/hello_static
	upx --best -q -o $@ $< > /dev/null

# A Windows program: Book 1, Chapter 25, section 25.13 (built here with GNU ld's PE mode).
out/hello.exe: $(WIN)/greet.asm $(WIN)/kernel32.def | out
	$(LLMC) -triple=x86_64-pc-windows-msvc -o out/greet.obj $(WIN)/greet.asm
	llvm-dlltool -m i386:x86-64 -D kernel32.dll -d $(WIN)/kernel32.def -l out/kernel32.lib
	ld -m i386pep -e start -o $@ out/greet.obj out/kernel32.lib

# A managed program: Java bytecode, compiled for Java 21 so that the version number is stable.
out/Hello.class: samples/Hello.java | out
	javac --release 21 -d out $<

# Two more instruction sets (Book 1, Chapters 29 and 30), as tiny ELF files.
out/tiny_riscv: samples/tiny_riscv.S | out
	$(LLMC) -triple=riscv64 -o out/tiny_riscv.o $<
	ld.lld -o $@ out/tiny_riscv.o
out/tiny_avr: samples/tiny_avr.S | out
	$(LLMC) -triple=avr -mcpu=atmega328p -o out/tiny_avr.o $<
	ld.lld --image-base=0 -e start -o $@ out/tiny_avr.o

# The first 16 bytes of a 64-bit Mach-O executable for x86-64, written by hand: this chapter cannot build or run Mach-O.
out/macho_header.bin: | out
	printf '\317\372\355\376\007\000\000\001\003\000\000\000\002\000\000\000' > $@

# Three files whose names lie.
out/notes.txt: out/hello_pie
	cp $< $@
out/noise.bin: | out
	python3 -c "import random, sys; r = random.Random(7); sys.stdout.buffer.write(bytes(r.randrange(256) for _ in range(8192)))" > $@
out/script.sh: | out
	printf '#!/bin/sh\necho hello from a script\n' > $@
	chmod +x $@

# The independent challenge: a packed program that calls itself a PDF.
out/challenge_plain: samples/challenge.c | out
	$(CC) -static -o $@ $<
out/invoice.pdf: out/challenge_plain
	upx --best -q -o $@ $< > /dev/null

# The three exercise files (copies under neutral names).
out/mystery_a: out/libgreet.so
	cp $< $@
out/mystery_b: out/hello_stripped
	cp $< $@
out/mystery_c: out/hello.exe
	cp $< $@

test: all
	python3 -I check_identify.py
	python3 -I ../../exercises/solutions/ch03/check_ch03.py
	$(MAKE) --no-print-directory prose

# The prose tests: what README.md shows is checked against the programs (tools/check_prose.py).
prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/03-identifying-an-executable

clean:
	rm -rf out

.PHONY: all test prose clean
