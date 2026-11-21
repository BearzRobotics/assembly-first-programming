# Chapter 9, exercise 5: how many writes to a pipe?

`./gdbb.sh ../../exercises/solutions/ch09/ex5-writes.gdb ../08-static-analysis/out/tally-stripped -q ../08-static-analysis/samples/scores.txt | cat` prints the program's three lines and `write calls: 1`. `strace -e trace=write ... | cat` agrees: `write(1, "1. margaret 99\n2. grace 97\n3. ad"..., 37) = 37`, one call for all 37 bytes.

**Why one:** the C library's standard output is **fully buffered** when it is not a terminal: `printf` appends to a buffer, and the whole buffer is written when the program exits (or the buffer fills). On a terminal, standard output is **line buffered**: each line would be its own `write`. The same program makes a different number of system calls depending on where its output goes, which is a good reason to run the experiment on the *real* use case.
