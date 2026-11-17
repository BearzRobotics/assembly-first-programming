# Chapter 33 -- Project 2. Python 3.14. The files are written by samples/gen.py (the answer key: the program that writes the format).
all: out/.built

out/.built: samples/gen.py
	python3 samples/gen.py out
	touch $@

# Run the grader on your parser:   make grade PARSER="python3 myparser.py"      (add CHALLENGE=1 for the challenge file)
PARSER ?= python3 ../../exercises/solutions/ch33/sglparse.py
grade: all
	python3 grade.py "$(PARSER)" $(if $(CHALLENGE),--challenge)

# (author only) regenerate expected.sha256 from the generator's records; the checker verifies it is up to date
expected: all
	python3 -c "import sys; sys.path.insert(0,'samples'); import gen, hashlib; gen.build('out'); \
	print(''.join(hashlib.sha256(gen.expected_csv(n).encode()).hexdigest()+'  '+n+chr(10) for n in sorted(gen.FILES)), end='')" > expected.sha256

clean:
	rm -rf out

test: all
	python3 -I ../../exercises/solutions/ch33/check_ch33.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/33-project-recover-unknown-file-format
