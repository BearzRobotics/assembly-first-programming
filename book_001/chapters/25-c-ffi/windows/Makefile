# The optional Windows project: greet.asm built on Linux with LLVM tools, run with Wine.
# On Windows itself the same steps work in a Developer Command Prompt with LLVM installed (see the chapter).
#
#   llvm-mc       assembles for Windows (a COFF object file), using the Windows target triple
#   llvm-dlltool  makes the IMPORT LIBRARY (kernel32.lib) from the list of names in kernel32.def; on Windows the
#                 Windows SDK already provides a real kernel32.lib
#   lld-link      LLVM's linker for Windows executables (apt install lld). GNU ld can also link PE files:
#                 `make greet_ld.exe`, used when lld-link is not installed.
LLMC := llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -g
LINK := $(shell command -v lld-link 2>/dev/null)

all: greet.exe

greet.obj: greet.asm
	$(LLMC) -o $@ greet.asm

kernel32.lib: kernel32.def
	llvm-dlltool -m i386:x86-64 -D kernel32.dll -d kernel32.def -l $@

ifeq ($(LINK),)
greet.exe: greet_ld.exe
	cp greet_ld.exe greet.exe
else
greet.exe: greet.obj kernel32.lib
	lld-link /entry:start /subsystem:console /nodefaultlib /out:greet.exe greet.obj kernel32.lib
endif

greet_ld.exe: greet.obj kernel32.lib
	ld -m i386pep -e start -o $@ greet.obj kernel32.lib

# Inspect: sections and relocations of the object file; the import table of the finished program.
show: greet.exe
	@echo "=== llvm-objdump -h greet.obj";   llvm-objdump -h greet.obj | sed -n '3,9p'
	@echo "=== llvm-objdump -r greet.obj (the relocations of .text)"; llvm-objdump -r greet.obj | sed -n '1,12p'
	@echo "=== llvm-readobj --coff-imports greet.exe"; llvm-readobj --coff-imports greet.exe

run: greet.exe
	@echo Zoe | WINEDEBUG=-all wine greet.exe

clean:
	rm -f greet.obj greet.exe greet_ld.exe kernel32.lib

.PHONY: all show run clean
