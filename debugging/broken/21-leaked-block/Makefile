LIB := ../../../projects/ose-character-manager/lib

all: echo

echo: echo.o
	ld -o echo echo.o

echo.o: echo.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f echo echo.o

.PHONY: all clean
