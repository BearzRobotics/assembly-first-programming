# Chapter 27: difficult samples. Every program is written for this book and harmless.
# gcc 15.2.0 (pinned; the prose test checks it), upx (Ubuntu package upx-ucl), gdb, Ghidra 12.2 headless (only for the README and the solution checker).
#   keycheck_sym   static, -O1, with symbols: the ANSWER KEY for the stripped one
#   keycheck       static, -O1, stripped                    (section 27.2)
#   keycheck_upx   keycheck packed with UPX --lzma          (section 27.4)
#   keycheck_bent  the same, with the packer's signatures overwritten so that `upx -d` refuses (section 27.4)
#   ref_sym        a different static program with symbols: used to NAME the library functions of keycheck (section 27.3)
#   antidebug      three anti-debugging checks, -O0, with symbols; antidebug_s stripped   (section 27.5)
#   plain, flat    the same function, plain and flattened/obfuscated, -O0     (section 27.6); flat_s is flat stripped
#   selfmod        decodes its key check into a new page and calls it   (section 27.7)
#   vm1, vm2       a key check written as bytecode for an interpreter; vm2 is stripped and numbered differently (the independent challenge)
CC := gcc
OUT := out
PROGS := keycheck_sym keycheck ref_sym keycheck_upx keycheck_bent antidebug antidebug_s plain flat flat_s selfmod vm1 vm2

all: $(PROGS:%=$(OUT)/%)

$(OUT)/keycheck_sym: samples/keycheck.c
	@mkdir -p $(OUT) && $(CC) -O1 -static -o $@ $<
$(OUT)/keycheck: samples/keycheck.c
	@mkdir -p $(OUT) && $(CC) -O1 -static -s -o $@ $<
$(OUT)/ref_sym: samples/ref.c
	@mkdir -p $(OUT) && $(CC) -O1 -static -o $@ $<
$(OUT)/keycheck_upx: $(OUT)/keycheck
	cp $< $@ && upx --lzma -q $@ >/dev/null
$(OUT)/keycheck_bent: $(OUT)/keycheck_upx
	python3 bend.py $< $@
$(OUT)/antidebug: samples/antidebug.c
	@mkdir -p $(OUT) && $(CC) -O0 -no-pie -o $@ $<
$(OUT)/antidebug_s: samples/antidebug.c
	@mkdir -p $(OUT) && $(CC) -O0 -no-pie -s -o $@ $<
$(OUT)/plain: samples/plain.c
	@mkdir -p $(OUT) && $(CC) -O0 -no-pie -o $@ $<
$(OUT)/flat: samples/flat.c
	@mkdir -p $(OUT) && $(CC) -O0 -no-pie -o $@ $<
$(OUT)/flat_s: samples/flat.c
	@mkdir -p $(OUT) && $(CC) -O0 -no-pie -s -o $@ $<
$(OUT)/payload.bin: samples/payload.s
	@mkdir -p $(OUT) && $(CC) -c -o $(OUT)/payload.o $< && objcopy -O binary -j .text $(OUT)/payload.o $@
$(OUT)/payload.h: $(OUT)/payload.bin samples/xorenc.py
	python3 samples/xorenc.py $< 0x5c $@
$(OUT)/selfmod: samples/selfmod.c $(OUT)/payload.h
	$(CC) -O1 -no-pie -I$(OUT) -o $@ $<
$(OUT)/vm%.h: answer-key/mkvm.py
	@mkdir -p $(OUT) && python3 answer-key/mkvm.py $* $@
$(OUT)/vm1: samples/vm.c $(OUT)/vm1.h
	$(CC) -O1 -no-pie -I. -Wno-unused-function -DVMHDR='"out/vm1.h"' -o $@ samples/vm.c
$(OUT)/vm2: samples/vm.c $(OUT)/vm2.h
	$(CC) -O1 -no-pie -s -I. -Wno-unused-function -DVMHDR='"out/vm2.h"' -o $@ samples/vm.c

# Ghidra's list of functions of the stripped static program (about a minute): section 27.3
$(OUT)/keycheck.functions: $(OUT)/keycheck
	../../tools/ghidra.sh $< functions > $@

readme: all $(OUT)/keycheck.functions
	python3 fill_blocks.py
test: all $(OUT)/keycheck.functions
	python3 -I ../../exercises/solutions/ch27/check_ch27.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/27-difficult-samples
prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/27-difficult-samples
clean:
	rm -rf $(OUT)
.PHONY: all readme test prose clean
