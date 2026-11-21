# Chapter 20: Native Windows Debugging.  Cross-built on Linux; debugged with GDB through Wine's gdbserver (a compatibility layer).
# Pinned: MinGW-w64 gcc 13-win32 (-O0 -g: DWARF in the PE file), clang 21.1.8 + lld-link (sehdemo), Wine 10.0, GDB 17.1.
MINGW := x86_64-w64-mingw32-gcc -O0 -g
CL    := clang --target=x86_64-pc-windows-msvc -O0 -fno-stack-protector -fno-ident -fms-extensions -fexceptions -fasync-exceptions
.PHONY: all test readme clean windows
all: out/dbgdemo.exe out/faults.exe out/plug.dll out/host.exe out/sehdemo.exe out/crashme.exe out/crashme-sym.exe

out/dbgdemo.exe: samples/dbgdemo.c
	@mkdir -p out && $(MINGW) -o $@ $<
out/faults.exe: samples/faults.c
	@mkdir -p out && $(MINGW) -o $@ $<
out/crashme.exe: samples/crashme.c
	@mkdir -p out && x86_64-w64-mingw32-gcc -O0 -s -o $@ $<
# the answer key's twin: the same code with its names (the checker compares the two layouts)
out/crashme-sym.exe: samples/crashme.c
	@mkdir -p out && x86_64-w64-mingw32-gcc -O0 -g -o $@ $<
out/plug.dll: samples/plug.c
	@mkdir -p out && $(MINGW) -shared -o $@ $<
out/host.exe: samples/host.c
	@mkdir -p out && $(MINGW) -o $@ $<
out/%.lib: %.def
	@mkdir -p out && llvm-dlltool -m i386:x86-64 -d $< -l $@
out/sehdemo.exe: samples/sehdemo.c out/kernel32.lib out/ntdll.lib
	$(CL) -c -o out/sehdemo.obj $<
	cd out && lld-link /nodefaultlib /brepro /subsystem:console /entry:mainCRTStartup /out:sehdemo.exe sehdemo.obj kernel32.lib ntdll.lib

readme: all
	python3 fill_blocks.py
test: all
	python3 ../../exercises/solutions/ch20/check_ch20.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/20-native-windows-debugging
# re-capture transcripts/ on a Windows guest (needs WINSSH, WINSCP and WINDEST: see ../19-building-a-windows-analysis-environment/winvm.py)
windows: all
	python3 capture_windows.py
clean:
	rm -rf out
