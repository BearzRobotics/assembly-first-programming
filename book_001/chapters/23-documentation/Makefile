# Nothing to build: this chapter is about documentation. (`all` first, so that tools/check_prose.py's `make` does not run the tests.)
all:
	@true

.PHONY: all

test:
	@python3 -I check_tools.py
	@$(MAKE) --no-print-directory prose

.PHONY: test

# The prose tests: outputs and numbers quoted in README.md are checked against the tools (tools/check_prose.py).
prose:
	@python3 -I ../../../tools/check_prose.py chapters/23-documentation

.PHONY: prose
