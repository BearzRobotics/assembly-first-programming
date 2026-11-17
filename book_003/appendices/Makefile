# Tests for Book 3's reference appendices (B onward). `make test` builds samples/ and runs the prose check on each appendix.
.PHONY: all test fill clean
all:
	@make -s -C samples
test:
	@python3 -I check_appendices.py
fill:
	@python3 -I check_appendices.py --fill
clean:
	@make -s -C samples clean
	@rm -rf check
