all:
	@echo build ../ch21-final first

test:
	@$(MAKE) -s -C ../ch21-final character >/dev/null && cd .. && python3 -I docs/check_docs.py

.PHONY: all test
