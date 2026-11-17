# Chapter 2 of Book 2: the workbench. The samples used here are Chapter 1's.
CH1 := ../01-what-is-reverse-engineering

all:
	$(MAKE) -s -C $(CH1) hello-secret hello-secret-stripped hello-vault

clean:
	$(MAKE) -s -C $(CH1) clean
	rm -rf work.tmp

.PHONY: all clean test prose
test: all
	./check_workbench.sh
	python3 -I ../../exercises/solutions/ch02/check_ch02.py
	$(MAKE) prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/02-building-the-analysis-workbench
