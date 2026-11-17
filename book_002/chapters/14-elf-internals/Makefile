# Chapter 14: ELF Internals. Pinned output: GCC 15.2.0, binutils 2.46 (Ubuntu 26.04).
CC := gcc
S  := samples

CURL := ../../case-study/out/stripped/src/curl

all: out/elfdemo out/elfdemo_nopie out/elfdemo_static out/elfdemo_staticpie out/elfdemo_stripped out/elfdemo_nosections out/libgreet.o out/plugin out/plugin_key out/plugin_host $(CURL) out/curl

out:
	mkdir -p out

# the shared library. -Wl,-soname gives it a name the loader can find.
out/libgreet.so: $(S)/libgreet.c | out
	$(CC) -O1 -fPIC -shared -Wl,-soname,libgreet.so -o $@ $<

# the default build: position-independent; finds the library next to itself (RUNPATH $ORIGIN)
out/elfdemo: $(S)/elfdemo.c out/libgreet.so
	$(CC) -O1 -Wl,-rpath,'$$ORIGIN' -o $@ $< -Lout -lgreet
# the same program at fixed addresses
out/elfdemo_nopie: $(S)/elfdemo.c out/libgreet.so
	$(CC) -O1 -no-pie -Wl,-rpath,'$$ORIGIN' -o $@ $< -Lout -lgreet
# and with the library's code copied in: no libgreet, no dynamic section (greet comes from libc's printf)
out/elfdemo_static: $(S)/elfdemo.c $(S)/libgreet.c
	$(CC) -O1 -static -o $@ $^
# static and position-independent: a PIE with the loader's work done by the program itself
out/elfdemo_staticpie: $(S)/elfdemo.c $(S)/libgreet.c
	$(CC) -O1 -static-pie -o $@ $^
# the library's object file, before linking (section 14.14: what the linker does to a hidden symbol)
out/libgreet.o: $(S)/libgreet.c | out
	$(CC) -O1 -fPIC -c -o $@ $<
out/elfdemo_stripped: out/elfdemo
	strip -o $@ $<
# section headers zeroed (section 14.4): the program still runs
out/elfdemo_nosections: out/elfdemo_stripped strip_sections.py
	python3 -I strip_sections.py $< $@

# the case study's stripped curl, under a short name (section 14.10)
$(CURL):
	$(MAKE) -C ../../case-study
out/curl: $(CURL) | out
	ln -sf ../../../case-study/out/stripped/src/curl $@

# the challenge: the reader gets out/plugin (stripped); out/plugin_key keeps its symbols (the answer key)
out/plugin_key: $(S)/plugin.c $(S)/plugin.vers | out
	$(CC) -O1 -fPIC -shared -Wl,-soname,libplug.so.3 -Wl,-rpath,/opt/plug/lib -Wl,--version-script,$(S)/plugin.vers -o $@ $< -lm
out/plugin: out/plugin_key
	strip -o $@ $<
out/plugin_host: $(S)/plugin_host.c | out
	$(CC) -O1 -o $@ $< -ldl

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch14/check_ch14.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/14-elf-internals

clean:
	rm -rf out

.PHONY: all test prose clean
