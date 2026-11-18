PROGS := countfile copyfile
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/file.inc $(LIB)/file_functions.inc
	$(LLMC) -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Tests: countfile and copyfile are checked against wc and cmp on files of awkward sizes (around the 16- and 4096-byte
# buffer sizes), on a pipe (where read returns pieces), and on every error path.
test: countfile copyfile
	@python3 -I check_files.py
	@echo "pass  (see check_files.py)"
	@$(MAKE) --no-print-directory prose

.PHONY: test

# The prose tests: listings, outputs and numbers quoted in README.md are checked against the programs (tools/check_prose.py).
prose: $(PROGS)
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch21-persistence
	@python3 -I ../../../tools/check_prose.py chapters/21-files

.PHONY: prose
