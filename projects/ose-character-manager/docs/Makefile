all:
	@echo build ../ch17-invariants first

test:
	@$(MAKE) -s -C ../ch17-invariants character >/dev/null && cd .. && python3 -I docs/check_docs.py

.PHONY: all test
