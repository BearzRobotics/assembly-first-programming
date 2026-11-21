# Chapter 23: Comparing Linux and Windows Builds.
# One source, built for Linux (clang 21.1.8 and gcc 15.2.0) and for Windows (clang for x86_64-w64-mingw32 and MinGW-w64 gcc 13-win32), all -O1:
#   out/linux/wcount-clang   out/linux/wcount-gcc   out/windows/wcount-clang.exe   out/windows/wcount-gcc.exe   (the Windows ones run under Wine only)
#   out/abi-x86_64-linux-gnu.o   out/abi-x86_64-pc-windows-msvc.o      the calling-convention functions, compiled never linked
#   out/linux/tally   out/windows/tally.exe (stripped)                  the challenge
# The mingw target of clang needs MinGW-w64's headers, libraries and libgcc: the flags below find them on Ubuntu.
MINGW := /usr/x86_64-w64-mingw32
GCCDIR := $(firstword $(wildcard /usr/lib/gcc/x86_64-w64-mingw32/*-win32))
CLANGW := clang --target=x86_64-w64-mingw32 --sysroot=$(MINGW) -fuse-ld=lld -L$(GCCDIR) -O1
WSRC := samples/wcount.c samples/plat_win.c
LSRC := samples/wcount.c samples/plat_linux.c
OUT := out
# Wine runs headless: its windows must not take the user's focus, so every Wine run goes through xvfb-run (a private X server)
XVFB := $(shell command -v xvfb-run >/dev/null && echo 'xvfb-run -a')
ALL := $(OUT)/linux/wcount-clang $(OUT)/linux/wcount-gcc $(OUT)/windows/wcount-clang.exe $(OUT)/windows/wcount-gcc.exe \
       $(OUT)/linux/tally $(OUT)/windows/tally.exe $(OUT)/abi-x86_64-linux-gnu.o $(OUT)/abi-x86_64-pc-windows-msvc.o

all: $(ALL)

$(OUT)/linux/wcount-clang: $(LSRC) samples/plat.h
	@mkdir -p $(OUT)/linux && clang -O1 -o $@ $(LSRC)
$(OUT)/linux/wcount-gcc: $(LSRC) samples/plat.h
	@mkdir -p $(OUT)/linux && gcc -O1 -o $@ $(LSRC)
$(OUT)/windows/wcount-clang.exe: $(WSRC) samples/plat.h
	@mkdir -p $(OUT)/windows && $(CLANGW) -o $@ $(WSRC)
$(OUT)/windows/wcount-gcc.exe: $(WSRC) samples/plat.h
	@mkdir -p $(OUT)/windows && x86_64-w64-mingw32-gcc -O1 -o $@ $(WSRC)
$(OUT)/linux/tally: samples/tally.c
	@mkdir -p $(OUT)/linux && gcc -O1 -s -o $@ $<
$(OUT)/windows/tally.exe: samples/tally.c
	@mkdir -p $(OUT)/windows && x86_64-w64-mingw32-gcc -O1 -s -o $@ $<
$(OUT)/abi-%.o: samples/abi.c
	@mkdir -p $(OUT) && clang --target=$* -O1 -fno-asynchronous-unwind-tables -fcf-protection=none -c -o $@ $<

readme: all
	$(XVFB) python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch23/check_ch23.py
	$(XVFB) python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/23-comparing-linux-and-windows-builds

clean:
	rm -rf $(OUT)
.PHONY: all readme test clean
