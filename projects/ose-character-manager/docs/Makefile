all:
	@echo build ../ch22-final first

test:
	@$(MAKE) -s -C ../ch22-final character >/dev/null && cd .. && python3 -I docs/check_docs.py

.PHONY: all test
