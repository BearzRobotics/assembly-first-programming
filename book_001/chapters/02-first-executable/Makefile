all: hello

hello: hello.o
	ld -o hello hello.o

hello.o: hello.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o hello.o hello.asm

run: hello
	./hello

# Optional 32-bit examples (not part of "all"): see Appendix C section C.8
hello32: hello32.o
	ld -m elf_i386 -o hello32 hello32.o

hello32.o: hello32.asm
	llvm-mc -filetype=obj -triple=i386-linux-gnu -g -o hello32.o hello32.asm

cdecl32: cdecl32.o
	ld -m elf_i386 -o cdecl32 cdecl32.o

cdecl32.o: cdecl32.asm
	llvm-mc -filetype=obj -triple=i386-linux-gnu -g -o cdecl32.o cdecl32.asm

clean:
	rm -f hello hello.o hello32 hello32.o cdecl32 cdecl32.o

.PHONY: all run clean

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/02-first-executable

.PHONY: prose
