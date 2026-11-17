# Chapter 6: Recognizing Compiler Output.
# patterns.c, mystery.c and challenge.c are compiled, never linked, by two compilers at five optimization levels:
#   out/gcc-O0/patterns.o ... out/clang-Os/challenge.o      (30 files)
# -fno-pie keeps the addresses of globals readable. Three more builds of patterns.c show one flag each (position-independent code,
# the stack protector, frame pointers), clang-msvc shows the Microsoft x64 convention, and exe/ holds whole programs for Ghidra.
# Pinned versions (the prose test checks them): gcc 15.2.0, clang 21.1.8.
OPTS := O0 O1 O2 O3 Os
SRCS := patterns mystery challenge
FLAGS := -fno-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables -fno-ident
OBJS := $(foreach s,$(SRCS),$(foreach c,gcc clang,$(foreach o,$(OPTS),out/$(c)-$(o)/$(s).o)))
EXES := $(foreach o,O0 O2,exe/gcc-$(o)/lv exe/clang-$(o)/lv) exe/gcc-O2/app

all: $(OBJS) out/gcc-O2-pie/patterns.o out/gcc-O2-ssp/patterns.o out/gcc-O2-fp/patterns.o out/clang-msvc/win.o $(EXES) magic

define COMPILE
out/$(1)-$(2)/$(3).o: samples/$(3).c
	@mkdir -p out/$(1)-$(2)
	$(1) -$(2) $(FLAGS) -c -o $$@ $$<
endef
$(foreach s,$(SRCS),$(foreach c,gcc clang,$(foreach o,$(OPTS),$(eval $(call COMPILE,$(c),$(o),$(s))))))

out/gcc-O2-pie/patterns.o: samples/patterns.c
	@mkdir -p out/gcc-O2-pie && gcc -O2 -fPIE -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables -fno-ident -c -o $@ $<
out/gcc-O2-ssp/patterns.o: samples/patterns.c
	@mkdir -p out/gcc-O2-ssp && gcc -O2 -fno-pie -fstack-protector-strong -fcf-protection=none -fno-asynchronous-unwind-tables -fno-ident -c -o $@ $<
out/gcc-O2-fp/patterns.o: samples/patterns.c
	@mkdir -p out/gcc-O2-fp && gcc -O2 -fno-omit-frame-pointer $(FLAGS) -c -o $@ $<
out/clang-msvc/win.o: samples/win.c
	@mkdir -p out/clang-msvc && clang --target=x86_64-pc-windows-msvc -O2 -c -o $@ $<

# whole programs for the decompiler (section 6.12): lv = patterns.c plus a main that calls sum_to; unstripped, so Ghidra shows the names
exe/gcc-%/lv: samples/patterns.c samples/lvmain.c
	@mkdir -p exe/gcc-$* && gcc -$* -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -o $@ samples/patterns.c samples/lvmain.c
exe/clang-%/lv: samples/patterns.c samples/lvmain.c
	@mkdir -p exe/clang-$* && clang -$* -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -o $@ samples/patterns.c samples/lvmain.c
exe/gcc-O2/app: samples/app.c
	@mkdir -p exe/gcc-O2 && gcc -O2 -fno-pie -no-pie -fcf-protection=none -o $@ $<

magic: samples/magic.c
	gcc -O2 -o $@ $<

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
readme: all
	python3 fill_blocks.py

# check_patterns.py checks what the text says the compilers did; the prose check proves every block of the README equals its command's output
test: all
	python3 check_patterns.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/06-recognizing-compiler-output

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/06-recognizing-compiler-output

clean:
	rm -rf out exe magic ghidra-project

.PHONY: all clean readme test prose
