# Chapter 30: Writing Behavioral Specifications. Pinned output: curl 8.23.0 (the case-study build), Python 3.14.
# The subject is the -r option of the case-study curl; the ZPK writer (Chapter 24) and the KVP server (Chapter 25) get the same treatment.
CURL := ../../case-study/out/stripped/src/curl
CH23 := ../24-reverse-engineering-binary-file-formats
CH24 := ../25-reverse-engineering-network-protocols

all: $(CURL) $(CH23)/out/zpkw $(CH24)/out/kvd

$(CURL):
	$(MAKE) -s -C ../../case-study
$(CH23)/out/zpkw:
	$(MAKE) -s -C $(CH23) all
$(CH24)/out/kvd:
	$(MAKE) -s -C $(CH24) all

clean:
	rm -rf out

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py

# cases/curl-range.jsonl is recorded from the real tool (the analyst's step); `make cases` re-records it
cases:
	python3 -I mkcases.py

test: all
	python3 -I ../../exercises/solutions/ch30/check_ch30.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/30-writing-behavioral-specifications
