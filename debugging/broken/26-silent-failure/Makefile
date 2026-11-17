all: report

report: report.o
	ld -o report report.o

report.o: report.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f report report.o

.PHONY: all clean
