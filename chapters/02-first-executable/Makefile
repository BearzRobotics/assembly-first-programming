all: hello

hello: hello.o
	ld -o hello hello.o

hello.o: hello.asm
	nasm -f elf64 -g -F dwarf -o hello.o hello.asm

run: hello
	./hello

# Optional 32-bit examples (not part of "all"): see Appendix C section C.8
hello32: hello32.o
	ld -m elf_i386 -o hello32 hello32.o

hello32.o: hello32.asm
	nasm -f elf32 -g -F dwarf -o hello32.o hello32.asm

cdecl32: cdecl32.o
	ld -m elf_i386 -o cdecl32 cdecl32.o

cdecl32.o: cdecl32.asm
	nasm -f elf32 -g -F dwarf -o cdecl32.o cdecl32.asm

clean:
	rm -f hello hello.o hello32 hello32.o cdecl32 cdecl32.o

.PHONY: all run clean
