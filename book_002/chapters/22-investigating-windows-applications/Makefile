# Chapter 22: Investigating Windows Applications.
# The samples are cross-built on Linux by MinGW-w64 (x86_64-w64-mingw32-gcc 13-win32) and its windres, and run, where they are run at all,
# under Wine (a compatibility layer, not Windows): every "ran" in the chapter means "ran under Wine 10.0".
# out/greeter.exe  console program        out/clicker.exe  GUI program with resources     out/host.exe + plugin.dll + helper.dll  run-time loading
# out/badge.exe    the challenge (stripped, wide-string options, messages in the string table)
CC := x86_64-w64-mingw32-gcc
RC := x86_64-w64-mingw32-windres
OUT := out
# Wine runs headless: its windows must not take the user's focus, so every Wine run goes through xvfb-run (a private X server)
XVFB := $(shell command -v xvfb-run >/dev/null && echo 'xvfb-run -a')
EXES := $(OUT)/greeter.exe $(OUT)/clicker.exe $(OUT)/host.exe $(OUT)/plugin.dll $(OUT)/helper.dll $(OUT)/badge.exe

all: $(EXES)

$(OUT)/greeter.exe: samples/greeter.c
	@mkdir -p $(OUT) && $(CC) -O1 $< -o $@
$(OUT)/clicker.res.o: samples/clicker.rc samples/resource.h samples/config.txt
	@mkdir -p $(OUT) && $(RC) -I samples $< -O coff -o $@
$(OUT)/clicker.exe: samples/clicker.c samples/resource.h $(OUT)/clicker.res.o
	$(CC) -O1 -mwindows samples/clicker.c $(OUT)/clicker.res.o -o $@
$(OUT)/helper.dll: samples/helper.c
	@mkdir -p $(OUT) && $(CC) -O1 -shared $< -o $@ -Wl,--out-implib,$(OUT)/libhelper.a
$(OUT)/plugin.dll: samples/plugin.c $(OUT)/helper.dll
	$(CC) -O1 -shared $< -o $@ -L$(OUT) -lhelper
$(OUT)/host.exe: samples/host.c
	@mkdir -p $(OUT) && $(CC) -O1 $< -o $@
$(OUT)/badge.res.o: samples/badge.rc
	@mkdir -p $(OUT) && $(RC) -I samples $< -O coff -o $@
$(OUT)/badge.exe: samples/badge.c $(OUT)/badge.res.o
	$(CC) -O1 -s samples/badge.c $(OUT)/badge.res.o -o $@ -lshell32

readme: all
	$(XVFB) python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch22/check_ch22.py
	$(XVFB) python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/22-investigating-windows-applications

clean:
	rm -rf $(OUT) greeter.log
.PHONY: all readme test clean
