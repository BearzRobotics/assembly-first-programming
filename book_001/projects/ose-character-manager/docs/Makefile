all:
	@echo build ../ch26-final first

test:
	@$(MAKE) -s -C ../ch26-final character >/dev/null && cd .. && python3 -I docs/check_docs.py

.PHONY: all test
