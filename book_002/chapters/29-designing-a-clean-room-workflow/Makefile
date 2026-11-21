# Chapter 29: Designing a Clean-Room Workflow. Pinned output: curl 8.23.0 (the case-study build), Python 3.14, binutils 2.46.
# The project of the chapter (curl's -r option, HTTP half) is rebuilt from nothing by story.sh into out/project/.
CURL := ../../case-study/out/stripped/src/curl

all: out/project/provenance.jsonl out/challenge/provenance.jsonl

$(CURL):
	$(MAKE) -s -C ../../case-study

out/project/provenance.jsonl: $(CURL) story.sh cr_init.py airlock.py review.py implcheck.py observe.py demo/impl-clean/range_impl.py demo/drafts/range-spec-v0.md
	@mkdir -p out
	./story.sh > out/story.txt

out/challenge/provenance.jsonl: out/project/provenance.jsonl mkchallenge.py
	./mkchallenge.py > /dev/null

clean:
	rm -rf out

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch29/check_ch29.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/29-designing-a-clean-room-workflow
