# Chapter 1 of Book 2: the two samples (the reader works from the binaries; the sources are the answer key).
CC := gcc
# Pinned build: gcc 15.2 on Ubuntu 26.04. Not position independent, no stack protector, no CET markers, no unwind tables:
# the simplest binary gcc will make, so the first investigation shows the idea and not the compiler's extras (Chapter 6 puts them back).
CFLAGS := -O0 -no-pie -fno-pie -fcf-protection=none -fno-stack-protector -fno-asynchronous-unwind-tables

all: hello-secret hello-vault

hello-secret: samples/hello_secret.c
	$(CC) $(CFLAGS) -o $@ $<

hello-vault: samples/hello_vault.c
	$(CC) $(CFLAGS) -o $@ $<

# A stripped copy of each (symbols removed), used from Chapter 3 on.
%-stripped: %
	cp $< $@ && strip $@

clean:
	rm -f hello-secret hello-vault hello-secret-stripped hello-vault-stripped trace.tmp

.PHONY: all clean test prose
test: all
	python3 -I ../../exercises/solutions/ch01/check_ch01.py
	$(MAKE) prose

prose:
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/01-what-is-reverse-engineering
