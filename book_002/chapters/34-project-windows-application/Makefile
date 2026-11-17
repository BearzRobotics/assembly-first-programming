# Chapter 34 (Project 3): Investigate a Native Windows Application. The program is cross-built by MinGW-w64 (x86_64-w64-mingw32-gcc 13-win32)
# and run under Wine (a compatibility layer, not Windows) headless. Real Windows was not used for this chapter (see section 34.9).
CC := x86_64-w64-mingw32-gcc
OUT := out
XVFB := $(shell command -v xvfb-run >/dev/null && echo 'xvfb-run -a')

all: $(OUT)/stockroom.exe $(OUT)/stockroom_key.exe $(OUT)/report_text.dll $(OUT)/report_csv.dll $(OUT)/lab/items.csv

$(OUT)/stockroom_key.exe: samples/stockroom.c
	@mkdir -p $(OUT) && $(CC) -O1 -g0 $< -o $@ -ladvapi32
# the reader gets the stripped program (no symbol table), exactly like Chapter 21's challenge
$(OUT)/stockroom.exe: $(OUT)/stockroom_key.exe
	x86_64-w64-mingw32-strip -s -o $@ $<
$(OUT)/report_text.dll: samples/report_text.c
	@mkdir -p $(OUT) && $(CC) -O1 -shared $< -o $@
$(OUT)/report_csv.dll: samples/report_csv.c
	@mkdir -p $(OUT) && $(CC) -O1 -shared $< -o $@
$(OUT)/lab/items.csv: lab/items.csv lab/stockroom.ini lab/stockroom-audit.ini $(OUT)/stockroom.exe $(OUT)/report_text.dll $(OUT)/report_csv.dll
	@mkdir -p $(OUT)/lab && cp lab/items.csv lab/stockroom.ini lab/stockroom-audit.ini $(OUT)/lab/ && cp $(OUT)/stockroom.exe $(OUT)/report_text.dll $(OUT)/report_csv.dll $(OUT)/lab/

# the first Wine run in a new private prefix prints start-up notices: do two runs so that none of them reaches a pinned block
$(OUT)/prefix/system.reg: $(OUT)/lab/items.csv
	@command -v wine >/dev/null && (cd $(OUT)/lab && for i in 1 2; do ../../winerun.sh stockroom.exe list >/dev/null 2>&1; done) || true
warm: all $(OUT)/prefix/system.reg

readme: warm
	$(XVFB) python3 fill_blocks.py

test: warm
	python3 -I ../../exercises/solutions/ch34/check_ch34.py
	$(XVFB) python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/34-project-windows-application

clean:
	rm -rf $(OUT)
.PHONY: all warm readme test clean
