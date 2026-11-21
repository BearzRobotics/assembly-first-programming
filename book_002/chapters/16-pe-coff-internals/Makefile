# Chapter 16: PE/COFF Internals. Everything here is built with MinGW-w64 (GCC 13-win32, binutils 2.4x for mingw) on Linux:
# the files are real PE32+ files, but they were NOT produced by Microsoft's tools. No step of `make test` needs Windows: the stored
# transcripts in vm/ come from one Windows 11 machine (see vm/collect.sh and `make vm`).
CC      := x86_64-w64-mingw32-gcc
WINDRES := x86_64-w64-mingw32-windres
DLLTOOL := x86_64-w64-mingw32-dlltool
LDFLAGS := -Wl,--no-insert-timestamp
# The Windows transcripts in vm/ were recorded from files built in this directory when it was still called 15-pe-coff-internals (before a chapter
# was inserted ahead of it): the build directory is in the debug information and so in the PE checksum. This map makes the build record that name.
OLDDIR  := $(subst 16-pe-coff-internals,15-pe-coff-internals,$(CURDIR))
DBGMAP  := -fdebug-prefix-map=$(CURDIR)=$(OLDDIR)
S       := samples

all: out/widget.dll out/pedemo.exe out/pedemo_cv.exe out/mystery.dll out/mystery_key.dll out/probe.exe out/msvc/hello_msvc.exe

out:
	mkdir -p out

out/widget.dll: $(S)/widget.c $(S)/widget.def | out
	$(CC) -O1 -shared $(LDFLAGS) -Wl,--image-base=0x180000000 -o $@ $< $(S)/widget.def -Wl,--out-implib,out/libwidget.dll.a
out/libwidget.dll.a: out/widget.dll
out/pedemo.res.o: $(S)/pedemo.rc | out
	$(WINDRES) -O coff -o $@ $<
out/pedemo.exe: $(S)/pedemo.c out/pedemo.res.o out/widget.dll
	$(CC) -O1 -g $(DBGMAP) $(LDFLAGS) -o $@ $< out/pedemo.res.o out/libwidget.dll.a
# the same program built by clang with CodeView debug information and a PDB (section 16.10)
out/pedemo_cv.exe: $(S)/pedemo.c out/pedemo.res.o out/widget.dll
	clang --target=x86_64-w64-windows-gnu -fuse-ld=lld -O1 -g -gcodeview $(DBGMAP) -Wl,--pdb=out/pedemo_cv.pdb -Wl,--no-insert-timestamp -o $@ $< out/pedemo.res.o out/libwidget.dll.a

# the challenge: the reader gets out/mystery.dll (stripped); out/mystery_key.dll keeps its symbols
out/mystery.res.o: $(S)/mystery.rc | out
	$(WINDRES) -O coff -o $@ $<
out/mystery_key.dll: $(S)/mystery.c $(S)/mystery.def out/mystery.res.o
	$(CC) -O1 -shared $(LDFLAGS) -Wl,--image-base=0x10000000 -Wl,--disable-dynamicbase -Wl,--disable-high-entropy-va -o $@ $< $(S)/mystery.def out/mystery.res.o -luser32
out/mystery.dll: $(S)/mystery.c $(S)/mystery.def out/mystery.res.o
	$(CC) -O1 -shared -s $(LDFLAGS) -Wl,--image-base=0x10000000 -Wl,--disable-dynamicbase -Wl,--disable-high-entropy-va -o $@ $< $(S)/mystery.def out/mystery.res.o -luser32

# Section 16.14: run on a real Windows machine (probe.exe is run there), and a PE built for the msvc target by clang + lld-link
out/probe.exe: $(S)/vm/probe.c | out
	$(CC) -O1 -o $@ $<
out/msvc/hello_msvc.exe: $(S)/vm/hello_msvc.c $(S)/vm/kernel32.def vm/build_msvc.sh | out
	sh vm/build_msvc.sh out/msvc

# `make vm` re-collects the transcripts in vm/ from a Windows machine (see vm/collect.sh for what it needs); `make test` does not need it
vm: all
	bash vm/collect.sh

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch16/check_ch16.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/16-pe-coff-internals

clean:
	rm -rf out

.PHONY: all test prose clean vm
