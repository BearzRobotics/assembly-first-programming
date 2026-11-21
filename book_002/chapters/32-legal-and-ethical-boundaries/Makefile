# Chapter 32: Legal and Ethical Boundaries. The prose is checked against the primary texts cached in reference/manuals/legal/.
all: ../../case-study/src/curl-8.23.0/COPYING

# the licence file of the pinned curl tarball (exercise 3): the case study fetches and unpacks it
../../case-study/src/curl-8.23.0/COPYING:
	$(MAKE) -s -C ../../case-study src/curl-8.23.0/configure

clean:
	@true

test: all
	python3 -I ../../exercises/solutions/ch32/check_ch32.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/32-legal-and-ethical-boundaries

# README.md is generated from README.tmpl.md (edit the template): quotations are re-checked against the cached texts by `make test`.
readme:
	python3 fill_blocks.py
