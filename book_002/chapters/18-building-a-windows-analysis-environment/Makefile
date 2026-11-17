# Chapter 18: Building a Windows Analysis Environment.  Everything here is cross-built on Linux; nothing needs Windows.
# Pinned: clang 21.1.8 and lld-link (LLVM 21.1.8) for x86_64-pc-windows-msvc; MinGW-w64 gcc 13-win32; Wine 10.0 (compatibility layer).
# symdemo.c and mystery18.c use no C runtime and no Windows SDK: import libraries are made from the .def files by llvm-dlltool.
CL     := clang --target=x86_64-pc-windows-msvc -O0 -fno-stack-protector -fno-ident -fdebug-compilation-dir=/book2/ch18
LINK   := lld-link /nodefaultlib /brepro
MINGW  := x86_64-w64-mingw32-gcc
.PHONY: all test readme clean windows
all: out/symdemo.exe out/symdemo-nodebug.exe out/hello_mingw.exe out/hello_mingw-stripped.exe out/mystery18.exe out/nopdb/symdemo.exe

out/%.lib: %.def
	@mkdir -p out
	llvm-dlltool -m i386:x86-64 -d $< -l $@

# with debug information: lld-link writes symdemo.pdb beside the .exe and a CodeView record that names it ("symdemo.pdb")
out/symdemo.exe: samples/symdemo.c out/kernel32.lib
	$(CL) -g -gcodeview -c -o out/symdemo.obj $<
	cd out && $(LINK) /subsystem:console /entry:mainCRTStartup /debug /pdbaltpath:symdemo.pdb /out:symdemo.exe symdemo.obj kernel32.lib
# the same program without /debug: no PDB, no debug directory
out/symdemo-nodebug.exe: samples/symdemo.c out/kernel32.lib
	$(CL) -c -o out/symdemo-nodebug.obj $<
	cd out && $(LINK) /subsystem:console /entry:mainCRTStartup /out:symdemo-nodebug.exe symdemo-nodebug.obj kernel32.lib

# the same file in a directory that has no PDB: what a debugger sees when it cannot find the symbols
out/nopdb/symdemo.exe: out/symdemo.exe
	@mkdir -p out/nopdb && cp $< $@

out/hello_mingw.exe: samples/hello_mingw.c
	@mkdir -p out
	$(MINGW) -O0 -g -o $@ $<
out/hello_mingw-stripped.exe: out/hello_mingw.exe
	x86_64-w64-mingw32-strip -o $@ $<

# the challenge: a GUI-subsystem program, no ASLR, no NX, a fixed base, and a PDB name that was written on someone else's machine
out/mystery18.exe: samples/mystery18.c out/kernel32.lib out/user32.lib
	$(CL) -g -gcodeview -c -o out/mystery18.obj $<
	cd out && $(LINK) /subsystem:windows /entry:WinMainCRTStartup /debug /base:0x400000 /dynamicbase:no /highentropyva:no /nxcompat:no \
	  '/pdbaltpath:C:\build\vault\release\mystery18.pdb' /out:mystery18.exe mystery18.obj kernel32.lib user32.lib

readme: all
	python3 fill_blocks.py
test: all
	python3 ../../exercises/solutions/ch18/check_ch18.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/18-building-a-windows-analysis-environment
# re-capture transcripts/ on a Windows guest (needs WINSSH, WINSCP and WINDEST: see winvm.py)
windows: all
	python3 capture_windows.py
clean:
	rm -rf out
