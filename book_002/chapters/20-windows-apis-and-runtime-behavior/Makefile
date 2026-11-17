# Chapter 20: Windows APIs and Runtime Behavior.  Cross-built on Linux (MinGW-w64 gcc 13-win32); run under Wine 10.0 (compatibility layer).
MINGW := x86_64-w64-mingw32-gcc
.PHONY: all test readme clean windows
all: out/apisurvey.exe out/plug2.dll out/conv-win.o out/conv-linux.o out/ntdirect.exe out/loaduser.exe out/decoy/plug2.dll out/solo/apisurvey.exe out/unknown20.exe

out/apisurvey.exe: samples/apisurvey.c
	@mkdir -p out && $(MINGW) -O0 -o $@ $< -ladvapi32
out/plug2.dll: samples/plug2.c
	@mkdir -p out && $(MINGW) -O0 -shared -o $@ $<

out/ntdirect.exe: samples/ntdirect.c
	@mkdir -p out && $(MINGW) -O0 -o $@ $<
out/loaduser.exe: samples/loaduser.c
	@mkdir -p out && $(MINGW) -O0 -o $@ $<
# a decoy DLL (same name, different behaviour) in its own directory, and a copy of the program with no DLL beside it
out/decoy/plug2.dll: samples/plug2b.c
	@mkdir -p out/decoy && $(MINGW) -O0 -shared -o $@ $<
out/solo/apisurvey.exe: out/apisurvey.exe
	@mkdir -p out/solo && cp $< $@

out/unknown20.exe: samples/unknown20.c
	@mkdir -p out && $(MINGW) -O0 -s -o $@ $<

CFLAGS := -O1 -fno-asynchronous-unwind-tables -fno-ident -fno-stack-protector -c
out/conv-win.o: samples/conv.c
	@mkdir -p out && $(MINGW) $(CFLAGS) -o $@ $<
out/conv-linux.o: samples/conv.c
	@mkdir -p out && gcc $(CFLAGS) -fno-pie -fcf-protection=none -o $@ $<

readme: all
	python3 fill_blocks.py
test: all
	python3 ../../exercises/solutions/ch20/check_ch20.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/20-windows-apis-and-runtime-behavior
# re-capture transcripts/ on a Windows guest (needs WINSSH, WINSCP and WINDEST: see ../18-building-a-windows-analysis-environment/winvm.py)
windows: all
	python3 capture_windows.py
clean:
	rm -rf out
